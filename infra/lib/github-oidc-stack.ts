import * as cdk from 'aws-cdk-lib/core';
import * as iam from 'aws-cdk-lib/aws-iam';
import { Construct } from 'constructs';

export interface GithubOidcStackProps extends cdk.StackProps {
  /** GitHub org/user + repo (e.g. 'kingstjo/pagepush') */
  repo: string;

  /** GitHub numeric user ID (from api.github.com/users/LOGIN) */
  userId: number;

  /** GitHub numeric repo ID (from api.github.com/repos/OWNER/REPO) */
  repoId: number;

  /** Branch allowed to assume the deploy role (default: 'main') */
  branch?: string;
}

export class GithubOidcStack extends cdk.Stack {
  public readonly deployRole: iam.Role;

  constructor(scope: Construct, id: string, props: GithubOidcStackProps) {
    super(scope, id, props);

    const branch = props.branch ?? 'main';
    const [owner, repo] = props.repo.split('/');

    // GitHub Actions OIDC provider
    const provider = new iam.OpenIdConnectProvider(this, 'GithubProvider', {
      url: 'https://token.actions.githubusercontent.com',
      clientIds: ['sts.amazonaws.com'],
    });

    // GitHub OIDC sub claim includes numeric IDs: repo:user@UID/repo@RID:ref:...
    const sub = `repo:${owner}@${props.userId}/${repo}@${props.repoId}:ref:refs/heads/${branch}`;

    // IAM role — scoped to exact repo + branch via pinned IDs
    this.deployRole = new iam.Role(this, 'DeployRole', {
      roleName: 'github-actions-pagepush',
      assumedBy: new iam.WebIdentityPrincipal(provider.openIdConnectProviderArn, {
        StringEquals: {
          'token.actions.githubusercontent.com:aud': 'sts.amazonaws.com',
          'token.actions.githubusercontent.com:sub': sub,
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
