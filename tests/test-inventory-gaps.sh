#!/usr/bin/env bash
source "$(dirname "$0")/inventory-lib.sh"

account denied
answer sa-east-1.rds.describe-db-instances.error <<<AccessDenied
answer sa-east-1.ec2.describe-vpcs <<<'{"Vpcs": [{"VpcId": "vpc-1", "IsDefault": true}]}'
expect "denied read" 2 "sa-east-1 read rds describe-db-instances AccessDenied" inventory
expect "other items are still listed" 2 "vpc-1 default network" inventory

account broken-answer
answer us-east-2.lambda.list-functions <<<'{"Functions": [{}]}'
expect "answer without an ID" 2 "lambda:function could not understand" inventory

account no-regions
answer us-east-1.ec2.describe-regions.error <<<UnauthorizedOperation
answer eu-west-3.ec2.describe-instances <<<'{"Reservations": [{"Instances": [{"InstanceId": "i-1", "State": {"Name": "running"}}]}]}'
expect "regions can't be listed" 2 "eu-west-3 ec2:instance i-1" inventory

finish
