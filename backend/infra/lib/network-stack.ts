import * as cdk from 'aws-cdk-lib';
import * as ec2 from 'aws-cdk-lib/aws-ec2';
import { Construct } from 'constructs';

export interface FckNatInstanceProps {
  readonly vpc: ec2.Vpc;
  readonly privateSubnets: ec2.ISubnet[];
  /**
   * Optional explicit AMI ID (for example, an official fck-nat ARM64 AMI in the target region).
   * When omitted, boots Amazon Linux 2023 ARM64 configured as a lightweight NAT instance via UserData,
   * which synthesizes offline without requiring live AWS AMI lookup credentials.
   */
  readonly fckNatAmiId?: string;
}

/**
 * Lightweight ARM64 (`t4g.nano`, ~$3.10/mo) NAT instance replacing AWS Managed NAT Gateway (~$32+/mo)
 * in Alpha/Indie environments while keeping RDS strictly private.
 */
export class FckNatInstance extends Construct {
  public readonly instance: ec2.Instance;
  public readonly securityGroup: ec2.SecurityGroup;

  constructor(scope: Construct, id: string, props: FckNatInstanceProps) {
    super(scope, id);

    this.securityGroup = new ec2.SecurityGroup(this, 'SecurityGroup', {
      vpc: props.vpc,
      description: 'Security group for lightweight ARM64 fck-nat egress instance',
      allowAllOutbound: true
    });

    this.securityGroup.addIngressRule(
      ec2.Peer.ipv4(props.vpc.vpcCidrBlock),
      ec2.Port.allTraffic(),
      'Allow outbound NAT traffic from private VPC subnets'
    );

    const machineImage = props.fckNatAmiId
      ? ec2.MachineImage.genericLinux({ [cdk.Stack.of(this).region]: props.fckNatAmiId })
      : ec2.MachineImage.latestAmazonLinux2023({ cpuType: ec2.AmazonLinuxCpuType.ARM_64 });

    const userData = ec2.UserData.forLinux();
    if (!props.fckNatAmiId) {
      userData.addCommands(
        'set -euo pipefail',
        'sysctl -w net.ipv4.ip_forward=1',
        'echo "net.ipv4.ip_forward = 1" > /etc/sysctl.d/99-summon-nat.conf',
        'dnf install -y nftables',
        'PRIMARY_IF=$(ip route show default | awk \'{print $5; exit}\')',
        'cat <<EOF > /etc/sysconfig/nftables.conf',
        'table ip nat {',
        '  chain postrouting {',
        '    type nat hook postrouting priority 100;',
        '    oifname "$PRIMARY_IF" masquerade',
        '  }',
        '}',
        'EOF',
        'sed -i "s|\\$PRIMARY_IF|$PRIMARY_IF|g" /etc/sysconfig/nftables.conf',
        'nft -f /etc/sysconfig/nftables.conf',
        'systemctl enable --now nftables'
      );
    }

    this.instance = new ec2.Instance(this, 'Instance', {
      vpc: props.vpc,
      vpcSubnets: { subnetType: ec2.SubnetType.PUBLIC },
      instanceType: ec2.InstanceType.of(ec2.InstanceClass.T4G, ec2.InstanceSize.NANO),
      machineImage,
      securityGroup: this.securityGroup,
      sourceDestCheck: false,
      associatePublicIpAddress: true,
      userData
    });

    props.privateSubnets.forEach((subnet, index) => {
      (subnet as ec2.Subnet).addRoute(`FckNatRoute${index}`, {
        routerType: ec2.RouterType.INSTANCE,
        routerId: this.instance.instanceId,
        destinationCidrBlock: '0.0.0.0/0'
      });
    });
  }
}

export interface NetworkStackProps extends cdk.StackProps {
  readonly stage: string;
  /** Flip to `true` via CDK context (`-c useManagedNatGateway=true`) to switch to Managed NAT Gateway. */
  readonly useManagedNatGateway: boolean;
  readonly fckNatAmiId?: string;
}

export class NetworkStack extends cdk.Stack {
  public readonly vpc: ec2.Vpc;
  public readonly lambdaSecurityGroup: ec2.SecurityGroup;
  public readonly dbSecurityGroup: ec2.SecurityGroup;
  public readonly lambdaSubnetSelection: ec2.SubnetSelection;
  public readonly dbSubnetSelection: ec2.SubnetSelection;

  constructor(scope: Construct, id: string, props: NetworkStackProps) {
    super(scope, id, props);

    const appSubnetType = props.useManagedNatGateway
      ? ec2.SubnetType.PRIVATE_WITH_EGRESS
      : ec2.SubnetType.PRIVATE_ISOLATED;

    this.vpc = new ec2.Vpc(this, 'SummonVpc', {
      vpcName: `summon-${props.stage}-vpc`,
      maxAzs: 2,
      natGateways: props.useManagedNatGateway ? 1 : 0,
      subnetConfiguration: [
        {
          name: 'public',
          subnetType: ec2.SubnetType.PUBLIC,
          cidrMask: 24
        },
        {
          name: 'private-app',
          subnetType: appSubnetType,
          cidrMask: 24
        },
        {
          name: 'private-data',
          subnetType: ec2.SubnetType.PRIVATE_ISOLATED,
          cidrMask: 24
        }
      ]
    });

    // Zero-cost S3 Gateway Endpoint so asset metadata & backup operations stay on the AWS backbone.
    this.vpc.addGatewayEndpoint('S3GatewayEndpoint', {
      service: ec2.GatewayVpcEndpointAwsService.S3
    });

    this.lambdaSubnetSelection = { subnetGroupName: 'private-app' };
    this.dbSubnetSelection = { subnetGroupName: 'private-data' };

    if (!props.useManagedNatGateway) {
      const appSubnets = this.vpc.selectSubnets(this.lambdaSubnetSelection).subnets;
      new FckNatInstance(this, 'FckNat', {
        vpc: this.vpc,
        privateSubnets: appSubnets,
        fckNatAmiId: props.fckNatAmiId
      });
    }

    this.lambdaSecurityGroup = new ec2.SecurityGroup(this, 'LambdaSecurityGroup', {
      vpc: this.vpc,
      description: 'Security group for Summon API and cleanup Lambdas',
      allowAllOutbound: true
    });

    this.dbSecurityGroup = new ec2.SecurityGroup(this, 'DatabaseSecurityGroup', {
      vpc: this.vpc,
      description: 'Security group for private Summon RDS PostgreSQL',
      allowAllOutbound: false
    });

    this.dbSecurityGroup.addIngressRule(
      this.lambdaSecurityGroup,
      ec2.Port.tcp(5432),
      'Allow PostgreSQL TLS traffic exclusively from Summon Lambdas'
    );
  }
}
