PACKER=$(shell which packer)
# arm64 or x86_64
ARCH?=arm64
VAR_FILE=${PWD}/variables.pkr.hcl
CONFIG_FILE=${PWD}/aws-ubuntu-devbox.pkr.hcl

.DEFAULT_GOAL := build
.PHONY: init build validate fmt

init:
	${PACKER} init ${CONFIG_FILE}

build: fmt validate
	${PACKER} build -var-file=${VAR_FILE} -var arch=${ARCH} ${CONFIG_FILE}

validate:
	${PACKER} validate -var-file=${VAR_FILE} -var arch=${ARCH} ${CONFIG_FILE}

fmt:
	${PACKER} fmt .
