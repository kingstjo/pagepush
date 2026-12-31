import * as cdk from 'aws-cdk-lib/core';
import * as s3 from 'aws-cdk-lib/aws-s3';
import * as lambda from 'aws-cdk-lib/aws-lambda';
import { Construct } from 'constructs';
import { COMPOSER_VERSIONS } from './composer-versions';

export class PagepushInfraStack extends cdk.Stack {
  public readonly sourceBucket: s3.Bucket;
  public readonly composerLayer: lambda.LayerVersion;

  constructor(scope: Construct, id: string, props?: cdk.StackProps) {
    super(scope, id, props);

    // Shared source bucket for all tenants
    this.sourceBucket = new s3.Bucket(this, 'SourceBucket', {
      eventBridgeEnabled: true,
      bucketName: `pagepush-sites-${this.account}`,
      versioned: true,
      blockPublicAccess: s3.BlockPublicAccess.BLOCK_ALL,
      removalPolicy: cdk.RemovalPolicy.RETAIN,
    });

    // Composer build layer — versions read from .Composer/Makefile
    this.composerLayer = new lambda.LayerVersion(this, 'ComposerLayer', {
      code: lambda.Code.fromAsset('../layers/build'),
      compatibleRuntimes: [lambda.Runtime.PROVIDED_AL2023],
      compatibleArchitectures: [lambda.Architecture.X86_64], // TODO: switch to ARM_64 when Composer supports arm64 Linux downloads
      description: `Composer CMS build layer: Pandoc ${COMPOSER_VERSIONS.pandoc}, YQ ${COMPOSER_VERSIONS.yq}, GNU Make`,
    });

    new cdk.CfnOutput(this, 'SourceBucketName', {
      value: this.sourceBucket.bucketName,
    });
  }
}
