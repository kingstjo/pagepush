import * as cdk from 'aws-cdk-lib/core';
import * as iam from 'aws-cdk-lib/aws-iam';
import { Construct } from 'constructs';

export interface GithubOidcStackProps extends cdk.StackProps {
  /** GitHub org/user + repo (e.g. 'kingstjo/pagepush') */
  repo: string;

  /** Branch allowed to assume the deploy role (default: 'main') */
  branch?: string;
}

export class GithubOidcStack extends cdk.Stack {
  public readonly deployRole: iam.Role;

  constructor(scope: Construct, id: string, props: GithubOidcStackProps) {
    super(scope, id, props);

    const branch = props.branch ?? 'main';

    // GitHub Actions OIDC provider
    const provider = new iam.OpenIdConnectProvider(this, 'GithubProvider', {
      url: 'https://token.actions.githubusercontent.com',
      clientIds: ['sts.amazonaws.com'],
    });

    // IAM role — scoped to main branch of the repo
    this.deployRole = new iam.Role(this, 'DeployRole', {
      roleName: 'github-actions-pagepush',
      assumedBy: new iam.WebIdentityPrincipal(provider.openIdConnectProviderArn, {
        StringEquals: {
          'token.actions.githubusercontent.com:aud': 'sts.amazonaws.com',
        },
        StringLike: {
          'token.actions.githubusercontent.com:sub': `repo:${props.repo}:ref:refs/heads/${branch}`,
        },
      }),
      description: `GitHub Actions deploy role for ${props.repo} (${branch} branch only)`,
      maxSessionDuration: cdk.Duration.hours(1),
    });

    // Permission: assume CDK bootstrap roles (they do the actual deploy work)
    this.deployRole.addToPrincipalPolicy(new iam.PolicyStatement({
      sid: 'AssumeCDKBootstrapRoles',
      actions: ['sts:AssumeRole', 'sts:TagSession'],
      resources: [`arn:aws:iam::${this.account}:role/cdk-*`],
    }));

    new cdk.CfnOutput(this, 'DeployRoleArn', {
      value: this.deployRole.roleArn,
      description: 'Add this ARN to your GitHub Actions workflow as role-to-assume',
    });
  }
}
