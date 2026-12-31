#!/opt/homebrew/opt/node/bin/node
import * as cdk from 'aws-cdk-lib/core';
import { PagepushInfraStack } from '../lib/infra-stack';
import { PagepushDemoStack } from '../lib/demo-stack';
import { GithubOidcStack } from '../lib/github-oidc-stack';
import { config } from '../lib/config';

const app = new cdk.App();

const env = {
  account: process.env.CDK_DEFAULT_ACCOUNT,
  region: process.env.CDK_DEFAULT_REGION,
};

// GitHub Actions OIDC — deploy this first from your laptop
new GithubOidcStack(app, 'PagepushGithubOidc', {
  env,
  ...config.github,
});

const infra = new PagepushInfraStack(app, 'PagepushInfra', { env });

// Demo tenant — comment out this block to remove it
new PagepushDemoStack(app, 'PagepushDemo', {
  env,
  sourceBucket: infra.sourceBucket,
  composerLayer: infra.composerLayer,
});
