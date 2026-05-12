SHELL := /bin/bash

.PHONY: check bootstrap postgres-bootstrap build push deploy verify service-info service-urls screenshots destroy destroy-metadata recreate docs-check

check:
	./scripts/check-prereqs.sh

bootstrap:
	./scripts/bootstrap.sh

postgres-bootstrap:
	./scripts/bootstrap-postgres.sh

build:
	./scripts/build-image.sh

push:
	./scripts/push-image.sh

deploy:
	./scripts/deploy.sh

verify:
	./scripts/verify.sh

service-info:
	./scripts/service-info.sh

service-urls:
	./scripts/service-info.sh

screenshots:
	./scripts/capture-airflow-screenshots.sh

destroy:
	./scripts/destroy.sh

destroy-metadata:
	./scripts/destroy-metadata.sh

recreate:
	./scripts/recreate.sh

docs-check:
	./scripts/docs-check.sh
