import * as fs from 'node:fs';
import * as path from 'node:path';
import * as cdk from 'aws-cdk-lib';
import * as apigwv2 from 'aws-cdk-lib/aws-apigatewayv2';
import * as apigwv2Integrations from 'aws-cdk-lib/aws-apigatewayv2-integrations';
import * as budgets from 'aws-cdk-lib/aws-budgets';
import * as cloudfront from 'aws-cdk-lib/aws-cloudfront';
import * as cloudfrontOrigins from 'aws-cdk-lib/aws-cloudfront-origins';
import * as ec2 from 'aws-cdk-lib/aws-ec2';
import * as events from 'aws-cdk-lib/aws-events';
import * as targets from 'aws-cdk-lib/aws-events-targets';
import * as iam from 'aws-cdk-lib/aws-iam';
import * as kms from 'aws-cdk-lib/aws-kms';
import * as lambda from 'aws-cdk-lib/aws-lambda';
import * as logs from 'aws-cdk-lib/aws-logs';
import * as rds from 'aws-cdk-lib/aws-rds';
import * as s3 from 'aws-cdk-lib/aws-s3';
import * as secretsmanager from 'aws-cdk-lib/aws-secretsmanager';
import { Construct } from 'constructs';

export interface ApiStackProps extends cdk.StackProps {
  readonly stage: string;
  readonly vpc: ec2.Vpc;
  readonly lambdaSubnetSelection: ec2.SubnetSelection;
  readonly lambdaSecurityGroup: ec2.SecurityGroup;
  readonly database: rds.DatabaseInstance;
  readonly dbSecret: secretsmanager.ISecret;
  readonly dataKey: kms.Key;
  readonly assetsBucket: s3.Bucket;
  readonly auth0M2mSecret: secretsmanager.ISecret;
  readonly stripeSecret: secretsmanager.ISecret;
  readonly appleSecret: secretsmanager.ISecret;
  readonly auth0Domain: string;
  readonly auth0Audience: string;
  readonly webPortalOrigin: string;
  readonly sesSenderEmail: string;
  readonly budgetAlertEmail: string;
}

export class ApiStack extends cdk.Stack {
  public readonly httpApi: apigwv2.HttpApi;
  public readonly apiLambda: lambda.Function;
  public readonly cleanupLambda: lambda.Function;
  public readonly webPortalBucket: s3.Bucket;
  public readonly webPortalDistribution: cloudfront.Distribution;

  constructor(scope: Construct, id: string, props: ApiStackProps) {
    super(scope, id, props);

    const isProd = props.stage === 'prod';
    const removalPolicy = isProd ? cdk.RemovalPolicy.RETAIN : cdk.RemovalPolicy.DESTROY;

    // Resolve the compiled Lambda bundle created by `npm run build` (`dist/lambda/lambda.js`).
    // Falls back to an inline stub if `cdk synth` runs before bundling so synth stays self-contained.
    const lambdaAssetDir = path.resolve(__dirname, '../../../dist/lambda');
    const lambdaCode = fs.existsSync(path.join(lambdaAssetDir, 'lambda.js'))
      ? lambda.Code.fromAsset(lambdaAssetDir)
      : lambda.Code.fromInline(
          'exports.handler = async () => ({ statusCode: 503, body: "Bundle missing; run npm run build." }); exports.nightlyCleanupHandler = async () => ({});'
        );

    const commonEnvironment: Record<string, string> = {
      SUMMON_STAGE: props.stage,
      DB_HOST: props.database.dbInstanceEndpointAddress,
      DB_PORT: props.database.dbInstanceEndpointPort,
      DB_NAME: 'summon',
      DB_SECRET_ARN: props.dbSecret.secretArn,
      ASSETS_BUCKET_NAME: props.assetsBucket.bucketName,
      KMS_KEY_ID: props.dataKey.keyArn,
      AUTH0_DOMAIN: props.auth0Domain,
      AUTH0_AUDIENCE: props.auth0Audience,
      AUTH0_M2M_SECRET_ARN: props.auth0M2mSecret.secretArn,
      STRIPE_SECRET_ARN: props.stripeSecret.secretArn,
      APPLE_SECRET_ARN: props.appleSecret.secretArn,
      APPLE_ENVIRONMENT: isProd ? 'PRODUCTION' : 'SANDBOX',
      APPLE_BUNDLE_ID: 'com.summon.app',
      WEB_PORTAL_ORIGIN: props.webPortalOrigin,
      SES_SENDER_EMAIL: props.sesSenderEmail
    };

    const apiLogGroup = new logs.LogGroup(this, 'ApiLambdaLogGroup', {
      logGroupName: `/aws/lambda/summon-${props.stage}-api`,
      retention: logs.RetentionDays.TWO_WEEKS,
      removalPolicy: cdk.RemovalPolicy.DESTROY
    });

    this.apiLambda = new lambda.Function(this, 'SummonApiLambda', {
      functionName: `summon-${props.stage}-api`,
      runtime: lambda.Runtime.NODEJS_22_X,
      architecture: lambda.Architecture.ARM_64,
      handler: 'lambda.handler',
      code: lambdaCode,
      memorySize: 512,
      timeout: cdk.Duration.seconds(29),
      vpc: props.vpc,
      vpcSubnets: props.lambdaSubnetSelection,
      securityGroups: [props.lambdaSecurityGroup],
      environment: commonEnvironment,
      logGroup: apiLogGroup
    });

    const cleanupLogGroup = new logs.LogGroup(this, 'NightlyCleanupLogGroup', {
      logGroupName: `/aws/lambda/summon-${props.stage}-nightly-cleanup`,
      retention: logs.RetentionDays.TWO_WEEKS,
      removalPolicy: cdk.RemovalPolicy.DESTROY
    });

    this.cleanupLambda = new lambda.Function(this, 'SummonNightlyCleanupLambda', {
      functionName: `summon-${props.stage}-nightly-cleanup`,
      runtime: lambda.Runtime.NODEJS_22_X,
      architecture: lambda.Architecture.ARM_64,
      handler: 'lambda.nightlyCleanupHandler',
      code: lambdaCode,
      memorySize: 512,
      timeout: cdk.Duration.minutes(5),
      vpc: props.vpc,
      vpcSubnets: props.lambdaSubnetSelection,
      securityGroups: [props.lambdaSecurityGroup],
      environment: commonEnvironment,
      logGroup: cleanupLogGroup
    });

    // Attach IAM policies directly onto the Lambda roles inside ApiStack (avoids mutating DataStack's KMS/S3 resource policies and prevents cross-stack cycles).
    const dataAccessPolicies = [
      new iam.PolicyStatement({
        actions: ['s3:GetObject', 's3:PutObject', 's3:DeleteObject', 's3:ListBucket'],
        resources: [props.assetsBucket.bucketArn, `${props.assetsBucket.bucketArn}/*`]
      }),
      new iam.PolicyStatement({
        actions: ['kms:Encrypt', 'kms:Decrypt', 'kms:GenerateDataKey', 'kms:DescribeKey'],
        resources: [props.dataKey.keyArn]
      }),
      new iam.PolicyStatement({
        actions: ['secretsmanager:GetSecretValue'],
        resources: [
          props.dbSecret.secretArn,
          props.auth0M2mSecret.secretArn,
          props.stripeSecret.secretArn,
          props.appleSecret.secretArn
        ]
      }),
      new iam.PolicyStatement({
        actions: ['ses:SendEmail', 'ses:SendRawEmail'],
        resources: ['*']
      })
    ];

    for (const fn of [this.apiLambda, this.cleanupLambda]) {
      for (const policy of dataAccessPolicies) {
        fn.addToRolePolicy(policy);
      }
    }

    const apiIntegration = new apigwv2Integrations.HttpLambdaIntegration(
      'SummonApiLambdaIntegration',
      this.apiLambda
    );

    this.httpApi = new apigwv2.HttpApi(this, 'SummonHttpApi', {
      apiName: `summon-${props.stage}-http-api`,
      corsPreflight: {
        allowOrigins: [props.webPortalOrigin],
        allowMethods: [
          apigwv2.CorsHttpMethod.GET,
          apigwv2.CorsHttpMethod.POST,
          apigwv2.CorsHttpMethod.PATCH,
          apigwv2.CorsHttpMethod.PUT,
          apigwv2.CorsHttpMethod.DELETE,
          apigwv2.CorsHttpMethod.OPTIONS
        ],
        allowHeaders: ['Authorization', 'Content-Type', 'X-Summon-Device-Id', 'Stripe-Signature'],
        maxAge: cdk.Duration.hours(1)
      }
    });

    this.httpApi.addRoutes({
      path: '/v1/{proxy+}',
      methods: [apigwv2.HttpMethod.ANY],
      integration: apiIntegration
    });

    this.httpApi.addRoutes({
      path: '/health',
      methods: [apigwv2.HttpMethod.GET],
      integration: apiIntegration
    });

    // Apply baseline default-stage throttling to protect the `db.t4g.micro` connection budget from spikes.
    const defaultStageCfn = this.httpApi.defaultStage?.node.defaultChild as
      | apigwv2.CfnStage
      | undefined;
    if (defaultStageCfn) {
      defaultStageCfn.defaultRouteSettings = {
        throttlingRateLimit: 100,
        throttlingBurstLimit: 200
      };
    }

    // Nightly retention pruning & orphan S3 PNG garbage collection at 04:00 UTC.
    const nightlyRule = new events.Rule(this, 'NightlyCleanupSchedule', {
      ruleName: `summon-${props.stage}-nightly-cleanup`,
      schedule: events.Schedule.cron({ minute: '0', hour: '4' })
    });
    nightlyRule.addTarget(new targets.LambdaFunction(this.cleanupLambda));

    // Static Hosted Web Account Portal (account.getsummon.app) via S3 + CloudFront OAC.
    this.webPortalBucket = new s3.Bucket(this, 'WebPortalBucket', {
      bucketName: `summon-web-portal-${props.stage}-${cdk.Stack.of(this).account}`,
      blockPublicAccess: s3.BlockPublicAccess.BLOCK_ALL,
      encryption: s3.BucketEncryption.S3_MANAGED,
      enforceSSL: true,
      removalPolicy,
      autoDeleteObjects: !isProd
    });

    this.webPortalDistribution = new cloudfront.Distribution(this, 'WebPortalDistribution', {
      comment: `Summon Web Account Portal (${props.stage})`,
      defaultRootObject: 'index.html',
      defaultBehavior: {
        origin: cloudfrontOrigins.S3BucketOrigin.withOriginAccessControl(this.webPortalBucket),
        viewerProtocolPolicy: cloudfront.ViewerProtocolPolicy.REDIRECT_TO_HTTPS,
        cachePolicy: cloudfront.CachePolicy.CACHING_OPTIMIZED
      },
      errorResponses: [
        {
          httpStatus: 403,
          responseHttpStatus: 200,
          responsePagePath: '/index.html',
          ttl: cdk.Duration.minutes(1)
        },
        {
          httpStatus: 404,
          responseHttpStatus: 200,
          responsePagePath: '/index.html',
          ttl: cdk.Duration.minutes(1)
        }
      ]
    });

    // AWS Budgets monthly cost guardrails at $30/mo and $100/mo.
    for (const amount of [30, 100]) {
      new budgets.CfnBudget(this, `MonthlyCostBudget${amount}`, {
        budget: {
          budgetName: `summon-${props.stage}-monthly-${amount}usd`,
          budgetType: 'COST',
          timeUnit: 'MONTHLY',
          budgetLimit: {
            amount,
            unit: 'USD'
          }
        },
        notificationsWithSubscribers: [
          {
            notification: {
              comparisonOperator: 'GREATER_THAN',
              notificationType: 'ACTUAL',
              threshold: 80,
              thresholdType: 'PERCENTAGE'
            },
            subscribers: [
              {
                subscriptionType: 'EMAIL',
                address: props.budgetAlertEmail
              }
            ]
          },
          {
            notification: {
              comparisonOperator: 'GREATER_THAN',
              notificationType: 'FORECASTED',
              threshold: 100,
              thresholdType: 'PERCENTAGE'
            },
            subscribers: [
              {
                subscriptionType: 'EMAIL',
                address: props.budgetAlertEmail
              }
            ]
          }
        ]
      });
    }

    new cdk.CfnOutput(this, 'HttpApiEndpoint', { value: this.httpApi.apiEndpoint });
    new cdk.CfnOutput(this, 'WebPortalDomain', { value: this.webPortalDistribution.distributionDomainName });
  }
}
