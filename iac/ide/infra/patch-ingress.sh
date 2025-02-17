#!/bin/sh
# patch-ingress.sh: Patch rendered manifests to add the ingressClassName.
# The ingress class name is passed as the first argument.

INGRESS_CLASS=$1
export INGRESS_CLASS

yq eval 'if .kind == "Ingress" then .spec.ingressClassName = env(INGRESS_CLASS) else . end' -