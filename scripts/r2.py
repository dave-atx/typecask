"""R2, Cloudflare's object storage, for the scripts that publish there: web-fonts.py and family-zips.py."""

import os

# What a file named by its bytes is served with: it never changes, so a browser keeps it for good.
FOREVER = "public, max-age=31536000, immutable"


def connect(bucket):
    """An S3 client for R2, or None without credentials, as in a local run. `bucket` is for whoever's reading an
    error: the credentials decide which buckets it can reach."""
    if not os.environ.get("R2_ACCESS_KEY_ID"):
        return None
    import boto3  # Only R2 needs it.

    print(f"Publishing to the {bucket} bucket", flush=True)
    return boto3.client(
        "s3",
        # R2_ENDPOINT points it at a stand-in, for a test against a local S3 server.
        endpoint_url=os.environ.get("R2_ENDPOINT")
        or f"https://{os.environ['CLOUDFLARE_ACCOUNT_ID']}.r2.cloudflarestorage.com",
        aws_access_key_id=os.environ["R2_ACCESS_KEY_ID"],
        aws_secret_access_key=os.environ["R2_SECRET_ACCESS_KEY"],
        region_name="auto",
    )


def sizes(client, bucket, prefix=""):
    """Every object under prefix, with its size in bytes."""
    found = {}
    for page in client.get_paginator("list_objects_v2").paginate(Bucket=bucket, Prefix=prefix):
        found.update((item["Key"], item["Size"]) for item in page.get("Contents", []))
    return found
