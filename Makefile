# Makefile to for TerraGrunt development
#
# Copyright © 2023 Translucent Computing Inc.

SHELL := /usr/bin/env bash

# Variables - Developer Tools
REGISTRY_URL := gcr.io/cloud-foundation-cicd
DOCKER_IMAGE_DEVELOPER_TOOLS := cft/developer-tools
DOCKER_TAG_VERSION_DEVELOPER_TOOLS := 1.23.7

# Help target to display available commands
.PHONY: help
help:
	@awk 'BEGIN {FS = ":.*?## "} /^[a-zA-Z_-]+:.*?## / {printf "\033[36m%-30s\033[0m %s\n", $$1, $$2}' $(MAKEFILE_LIST)

# Generate documentation
.PHONY: docker_generate_docs
docker_generate_docs: ## Generate docs
	docker run --rm -it \
		-v $(CURDIR):/workspace \
		$(REGISTRY_URL)/${DOCKER_IMAGE_DEVELOPER_TOOLS}:${DOCKER_TAG_VERSION_DEVELOPER_TOOLS} \
		/bin/bash -c 'source /usr/local/bin/task_helper_functions.sh && generate_docs'


# Enter docker container for local development
.PHONY: docker_run
docker_run: ## Enter docker container for local development
	docker run --rm -it \
		-e CFT_DISABLE_INIT_CREDENTIALS=yes \
		-v "$(CURDIR)":/workspace \
		$(REGISTRY_URL)/${DOCKER_IMAGE_DEVELOPER_TOOLS}:${DOCKER_TAG_VERSION_DEVELOPER_TOOLS} \
		/bin/bash

# Check versions of devops tools in the docker container
.PHONY: docker_check_versions
docker_check_versions: ## Check versions of devops tools in the docker container
	docker run --rm -it \
		-v "$(CURDIR)":/workspace \
		$(REGISTRY_URL)/${DOCKER_IMAGE_DEVELOPER_TOOLS}:${DOCKER_TAG_VERSION_DEVELOPER_TOOLS} \
		/bin/bash -c '\
			echo "Terraform Version:" && terraform version && \
			echo && echo "Terragrunt Version:" && terragrunt --version && \
			echo && echo "Kubectl Version:" && kubectl version --client'

# Start SSH Tunnel/Proxy
.PHONY: start_proxy
start_proxy: ## Start SSH Tunnel/Proxy
	@./scripts/start_ssh_tunnel.sh

# Stop SSH Tunnel/Proxy
.PHONY: stop_proxy
stop_proxy: ## Stop SSH Tunnel/Proxy
	@./scripts/stop_ssh_tunnel.sh

.PHONY: convert_diagrams
convert_diagrams: ## Convert Graphviz .dot files in docs/diagram folder to PNG files
	@if ls docs/diagrams/*.dot > /dev/null 2>&1; then \
	  for dotfile in docs/diagrams/*.dot; do \
	    echo "Converting $$dotfile to PNG..."; \
	    dot -Tpng "$$dotfile" -o "$${dotfile%.dot}.png"; \
	  done; \
	else \
	  echo "No .dot files found in docs/diagram."; \
	fi