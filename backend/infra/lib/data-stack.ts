import * as cdk from 'aws-cdk-lib';
import * as ec2 from 'aws-cdk-lib/aws-ec2';
import * as kms from 'aws-cdk-lib/aws-kms';
import * as rds from 'aws-cdk-lib/aws-rds';
import * as s3 from 'aws-cdk-lib/aws-s3';
import * as secretsmanager from 'aws-cdk-lib/aws-secretsmanager';
import { Construct } from 'constructs';

export interface DataStackProps extends cdk.StackProps {
  readonly stage: string;
  readonly vpc: ec2.Vpc;
  readonly dbSubnetSelection: ec2.SubnetSelection;
  readonly dbSecurityGroup: ec2.SecurityGroup;
  readonly webPortalOrigin: string;
}

export class DataStack extends cdk.Stack {
  public readonly dataKey: kms.Key;
  public readonly database: rds.DatabaseInstance;
  public readonly dbSecret: secretsmanager.ISecret;
  public readonly assetsBucket: s3.Bucket;
  public readonly auth0M2mSecret: secretsmanager.Secret;
  public readonly stripeSecret: secretsmanager.Secret;
  public readonly appleSecret: secretsmanager.Secret;

  constructor(scope: Construct, id: string, props: DataStackProps) {
    super(scope, id, props);

    const isProd = props.stage === 'prod';
    const removalPolicy = isProd ? cdk.RemovalPolicy.RETAIN : cdk.RemovalPolicy.DESTROY;

    this.dataKey = new kms.Key(this, 'SummonDataKey', {
      alias: `alias/summon-${props.stage}-data`,
      description: 'KMS key encrypting Summon RDS PostgreSQL, S3 assets, and stored IdP refresh tokens',
      enableKeyRotation: true,
      removalPolicy
    });

    const engine = rds.DatabaseInstanceEngine.postgres({
      version: rds.PostgresEngineVersion.of('16.6', '16')
    });

    const parameterGroup = new rds.ParameterGroup(this, 'PostgresParameterGroup', {
      engine,
      description: 'Enforce TLS connections to Summon PostgreSQL',
      parameters: {
        'rds.force_ssl': '1'
      }
    });

    this.database = new rds.DatabaseInstance(this, 'SummonPostgres', {
      instanceIdentifier: `summon-${props.stage}-pg`,
      engine,
      instanceType: ec2.InstanceType.of(ec2.InstanceClass.T4G, ec2.InstanceSize.MICRO),
      allocatedStorage: 20,
      maxAllocatedStorage: 100,
      storageType: rds.StorageType.GP3,
      storageEncrypted: true,
      storageEncryptionKey: this.dataKey,
      publiclyAccessible: false,
      vpc: props.vpc,
      vpcSubnets: props.dbSubnetSelection,
      securityGroups: [props.dbSecurityGroup],
      databaseName: 'summon',
      credentials: rds.Credentials.fromGeneratedSecret('summon_admin', {
        secretName: `summon/${props.stage}/rds-credentials`,
        encryptionKey: this.dataKey
      }),
      parameterGroup,
      backupRetention: cdk.Duration.days(7),
      deletionProtection: isProd,
      removalPolicy
    });

    if (!this.database.secret) {
      throw new Error('Expected RDS DatabaseInstance to create a generated credentials secret.');
    }
    this.dbSecret = this.database.secret;

    this.assetsBucket = new s3.Bucket(this, 'SyncAssetsBucket', {
      bucketName: `summon-sync-assets-${props.stage}-${cdk.Stack.of(this).account}`,
      blockPublicAccess: s3.BlockPublicAccess.BLOCK_ALL,
      encryption: s3.BucketEncryption.KMS,
      encryptionKey: this.dataKey,
      enforceSSL: true,
      versioned: false,
      cors: [
        {
          allowedMethods: [s3.HttpMethods.PUT, s3.HttpMethods.GET, s3.HttpMethods.HEAD],
          allowedOrigins: [props.webPortalOrigin],
          allowedHeaders: ['Content-Type', 'Content-Length', 'x-amz-server-side-encryption'],
          exposedHeaders: ['ETag'],
          maxAge: 300
        }
      ],
      lifecycleRules: [
        {
          id: 'AbortIncompleteMultipartUploads',
          abortIncompleteMultipartUploadAfter: cdk.Duration.days(1)
        },
        {
          id: 'ExpireTemporaryExports',
          prefix: 'exports/',
          expiration: cdk.Duration.days(1)
        }
      ],
      removalPolicy,
      autoDeleteObjects: !isProd
    });

    // Placeholder Secrets Manager secrets populated securely outside Git during account setup.
    this.auth0M2mSecret = new secretsmanager.Secret(this, 'Auth0M2mSecret', {
      secretName: `summon/${props.stage}/auth0-m2m`,
      description: 'Auth0 Machine-to-Machine clientId/clientSecret for user management and IdP token reads',
      encryptionKey: this.dataKey,
      generateSecretString: {
        secretStringTemplate: JSON.stringify({ clientId: 'REPLACE_ME', clientSecret: 'REPLACE_ME' }),
        generateStringKey: 'placeholderNonce'
      }
    });

    this.stripeSecret = new secretsmanager.Secret(this, 'StripeSecret', {
      secretName: `summon/${props.stage}/stripe`,
      description: 'Stripe API secret key, webhook signing secret, and Pro price IDs',
      encryptionKey: this.dataKey,
      generateSecretString: {
        secretStringTemplate: JSON.stringify({
          secretKey: 'REPLACE_ME',
          webhookSecret: 'REPLACE_ME',
          proLifetimePriceId: 'REPLACE_ME',
          proMonthlyPriceId: 'REPLACE_ME',
          proAnnualPriceId: 'REPLACE_ME'
        }),
        generateStringKey: 'placeholderNonce'
      }
    });

    this.appleSecret = new secretsmanager.Secret(this, 'AppleSecret', {
      secretName: `summon/${props.stage}/apple-credentials`,
      description: 'Apple App Store Server API / Root CA config and Sign in with Apple .p8 key for revocation',
      encryptionKey: this.dataKey,
      generateSecretString: {
        secretStringTemplate: JSON.stringify({
          teamId: 'REPLACE_ME',
          keyId: 'REPLACE_ME',
          clientId: 'com.summon.app',
          privateKeyPem: 'REPLACE_ME',
          appAppleId: 0,
          rootCAsBase64: []
        }),
        generateStringKey: 'placeholderNonce'
      }
    });

    new cdk.CfnOutput(this, 'DatabaseEndpoint', { value: this.database.dbInstanceEndpointAddress });
    new cdk.CfnOutput(this, 'AssetsBucketName', { value: this.assetsBucket.bucketName });
  }
}
