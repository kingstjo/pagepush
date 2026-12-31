import * as cdk from 'aws-cdk-lib/core';
import * as s3 from 'aws-cdk-lib/aws-s3';
import * as s3deploy from 'aws-cdk-lib/aws-s3-deployment';
import * as lambda from 'aws-cdk-lib/aws-lambda';
import { Construct } from 'constructs';
import { PagepushSite } from './pagepush-site';

export interface PagepushDemoStackProps extends cdk.StackProps {
  sourceBucket: s3.IBucket;
  composerLayer: lambda.ILayerVersion;
}

export class PagepushDemoStack extends cdk.Stack {
  constructor(scope: Construct, id: string, props: PagepushDemoStackProps) {
    super(scope, id, props);

    const demoSite = new PagepushSite(this, 'Demo', {
      sourceBucket: props.sourceBucket,
      deployBucket: new s3.Bucket(this, 'DemoHosting', {
        blockPublicAccess: s3.BlockPublicAccess.BLOCK_ALL,
        removalPolicy: cdk.RemovalPolicy.DESTROY,
      }),
      pagepushLayer: props.composerLayer,
      contentPrefix: 'demo/content/',
      configPrefix: 'demo/config/',
    });

    // Seed the source bucket with demo content — gives new users a working site on first deploy
    new s3deploy.BucketDeployment(this, 'DemoContent', {
      sources: [s3deploy.Source.asset('../content')],
      destinationBucket: props.sourceBucket,
      destinationKeyPrefix: 'demo/content/',
    });

    new cdk.CfnOutput(this, 'DemoDistributionUrl', {
      value: `https://${demoSite.distribution.distributionDomainName}`,
    });
  }
}
