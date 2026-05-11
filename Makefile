SHELL := /bin/bash

.PHONY: check bootstrap build push deploy verify destroy recreate docs-check

check:
	./scripts/check-prereqs.sh

bootstrap:
	./scripts/bootstrap.sh

build:
	./scripts/build-image.sh

push:
	./scripts/push-image.sh

deploy:
	./scripts/deploy.sh

verify:
	./scripts/verify.sh

destroy:
	./scripts/destroy.sh

recreate:
	./scripts/recreate.sh

docs-check:
	./scripts/docs-check.sh
