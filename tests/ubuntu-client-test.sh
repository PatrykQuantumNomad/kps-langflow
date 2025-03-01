#!/usr/bin/env bash

# Used testing PostgreSQL connection.

kubectl run -n kubert-langflow ubuntu-test \
  --image=ubuntu:22.04 \
  --restart=Never \
  --rm -it --overrides='
{
  "apiVersion": "v1",
  "kind": "Pod",
  "metadata": {
    "annotations": {
      "linkerd.io/inject": "disabled"
    }, 
    "labels": {
      "postgresql-langflow-client": "true"
    }
  },
  "spec": {
    "containers": [
      {
        "name": "ubuntu-test",
        "image": "ubuntu:22.04",
        "stdin": true,
        "tty": true,
        "volumeMounts": [
          {
            "mountPath": "/etc/certs",
            "name": "db-certs",
            "readOnly": true
          }
        ]
      }
    ],
    "volumes": [
      {
        "name": "db-certs",
        "secret": {
          "secretName": "database-langflow-tls"
        }
      }
    ]
  }
}'