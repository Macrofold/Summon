#!/usr/bin/env node
import * as cdk from 'aws-cdk-lib';
import { ApiStack } from '../lib/api-stack';
import { DataStack } from '../lib/data-stack';
import { NetworkStack } from '../lib/network-stack';

const app = new cdk.App();

const stage = String(app.node.tryGetContext('stage') ?? 'staging');
const region = String(app.node.tryGetContext('region') ?? process.env.CDK_DEFAULT_REGION ?? 'us-east-1');
const account = process.env.CDK_DEFAULT_ACCOUNT ?? '000000000000';
const useManagedNatGateway =
  String(app.node.tryGetContext('useManagedNatGateway') ?? 'false').toLowerCase() === 'true';
const fckNatAmiId = app.node.tryGetContext('fckNatAmiId') as string | undefined;
const webPortalOrigin = String(app.node.tryGetContext('webPortalOrigin') ?? 'https://account.getsummon.app');
const auth0Domain = String(app.node.tryGetContext('auth0Domain') ?? 'auth.getsummon.app');
const auth0Audience = String(app.node.tryGetContext('auth0Audience') ?? 'https://api.getsummon.app');
const sesSenderEmail = String(app.node.tryGetContext('sesSenderEmail') ?? 'no-reply@getsummon.app');
const budgetAlertEmail = String(app.node.tryGetContext('budgetAlertEmail') ?? 'alerts@getsummon.app');

const env: cdk.Environment = { account, region };

const networkStack = new NetworkStack(app, `Summon-${stage}-Network`, {
  env,
  stage,
  useManagedNatGateway,
  fckNatAmiId
});

const dataStack = new DataStack(app, `Summon-${stage}-Data`, {
  env,
  stage,
  vpc: networkStack.vpc,
  dbSubnetSelection: networkStack.dbSubnetSelection,
  dbSecurityGroup: networkStack.dbSecurityGroup,
  webPortalOrigin
});
dataStack.addStackDependency(networkStack);

const apiStack = new ApiStack(app, `Summon-${stage}-Api`, {
  env,
  stage,
  vpc: networkStack.vpc,
  lambdaSubnetSelection: networkStack.lambdaSubnetSelection,
  lambdaSecurityGroup: networkStack.lambdaSecurityGroup,
  database: dataStack.database,
  dbSecret: dataStack.dbSecret,
  dataKey: dataStack.dataKey,
  assetsBucket: dataStack.assetsBucket,
  auth0M2mSecret: dataStack.auth0M2mSecret,
  stripeSecret: dataStack.stripeSecret,
  appleSecret: dataStack.appleSecret,
  auth0Domain,
  auth0Audience,
  webPortalOrigin,
  sesSenderEmail,
  budgetAlertEmail
});
apiStack.addStackDependency(dataStack);
