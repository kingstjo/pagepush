import * as cdk from 'aws-cdk-lib/core';
import * as s3 from 'aws-cdk-lib/aws-s3';
import { AwsCliLayer } from 'aws-cdk-lib/lambda-layer-awscli';
import * as events from 'aws-cdk-lib/aws-events';
import * as targets from 'aws-cdk-lib/aws-events-targets';
import * as lambda from 'aws-cdk-lib/aws-lambda';
import * as cloudfront from 'aws-cdk-lib/aws-cloudfront';
import * as origins from 'aws-cdk-lib/aws-cloudfront-origins';
import * as iam from 'aws-cdk-lib/aws-iam';
import * as logs from 'aws-cdk-lib/aws-logs';
import { Construct } from 'constructs';

export interface PagepushSiteProps {
  /** Shared source bucket containing tenant content and config */
  sourceBucket: s3.IBucket;

  /** Per-tenant deploy bucket for built output */
  deployBucket: s3.Bucket;

  /** Composer build Lambda layer */
  pagepushLayer: lambda.ILayerVersion;

  /** S3 prefix for tenant content (e.g. 'acme/content/') */
  contentPrefix: string;

  /** S3 prefix for tenant config (e.g. 'acme/config/') */
  configPrefix: string;

  /** Optional custom domain for CloudFront */
  domainName?: string;

  /** Optional ACM certificate ARN (must be in us-east-1) */
  certificateArn?: string;

  /** Override build targets (default: 'index.html') */
  composerTargets?: string;
}

export class PagepushSite extends Construct {
  public readonly distribution: cloudfront.Distribution;
  public readonly buildFunction: lambda.Function;

  constructor(scope: Construct, id: string, props: PagepushSiteProps) {
    super(scope, id);

    // Lambda function — Composer build runner
    this.buildFunction = new lambda.Function(this, 'BuildFunction', {
      runtime: lambda.Runtime.PROVIDED_AL2023,
      architecture: lambda.Architecture.X86_64, // TODO: switch to ARM_64 when Composer supports arm64 Linux downloads
      handler: 'bootstrap',
      code: lambda.Code.fromAsset('../lambda'),
      layers: [props.pagepushLayer, new AwsCliLayer(this, 'AwsCli')],
      memorySize: 256,
      timeout: cdk.Duration.seconds(60),
      logGroup: new logs.LogGroup(this, 'BuildLogs', {
        retention: logs.RetentionDays.TWO_WEEKS,
        removalPolicy: cdk.RemovalPolicy.DESTROY,
      }),
      environment: {
        SOURCE_BUCKET: props.sourceBucket.bucketName,
        DEPLOY_BUCKET: props.deployBucket.bucketName,
        CONTENT_PREFIX: props.contentPrefix,
        CONFIG_PREFIX: props.configPrefix,
        ...(props.composerTargets && { COMPOSER_TARGETS: props.composerTargets }),
      },
    });

    // IAM — least privilege per SPEC.md Lambda Execution Role
    // Source bucket: read + list (aws s3 sync requires ListBucket at bucket level)
    props.sourceBucket.grantRead(this.buildFunction);

    // Deploy bucket: read + write + list + delete (sync --delete)
    props.deployBucket.grantReadWrite(this.buildFunction);
    props.deployBucket.grantDelete(this.buildFunction);

    // CloudFront distribution
    const certificate = props.certificateArn
      ? cloudfront.ViewerCertificate.fromAcmCertificate(
          // Certificate must be in us-east-1
          { certificateArn: props.certificateArn, env: { region: 'us-east-1' } } as any,
          { aliases: props.domainName ? [props.domainName] : undefined },
        )
      : undefined;

    this.distribution = new cloudfront.Distribution(this, 'Distribution', {
      defaultBehavior: {
        origin: origins.S3BucketOrigin.withOriginAccessControl(props.deployBucket),
        viewerProtocolPolicy: cloudfront.ViewerProtocolPolicy.REDIRECT_TO_HTTPS,
      },
      defaultRootObject: 'index.html',
      priceClass: cloudfront.PriceClass.PRICE_CLASS_100,
      minimumProtocolVersion: cloudfront.SecurityPolicyProtocol.TLS_V1_2_2021,
      ...(props.domainName && { domainNames: [props.domainName] }),
    });

    // Grant Lambda permission to invalidate CloudFront cache
    this.buildFunction.addToRolePolicy(new iam.PolicyStatement({
      actions: ['cloudfront:CreateInvalidation'],
      resources: [`arn:aws:cloudfront::${cdk.Aws.ACCOUNT_ID}:distribution/${this.distribution.distributionId}`],
    }));

    // Pass distribution ID to Lambda for cache invalidation
    this.buildFunction.addEnvironment('CLOUDFRONT_DISTRIBUTION_ID', this.distribution.distributionId);

    // EventBridge rule — rebuild on any change in the tenant prefix
    // Uses EventBridge instead of S3 notifications to avoid cross-stack circular dependencies
    const tenantPrefix = props.contentPrefix.replace(/content\/$/, '');
    new events.Rule(this, 'BuildTrigger', {
      eventPattern: {
        source: ['aws.s3'],
        detailType: ['Object Created'],
        detail: {
          bucket: { name: [props.sourceBucket.bucketName] },
          object: { key: [{ prefix: tenantPrefix }] },
        },
      },
      targets: [new targets.LambdaFunction(this.buildFunction)],
    });
  }
}
