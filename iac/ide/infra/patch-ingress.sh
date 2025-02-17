#!/bin/sh
# patch-ingress.sh: Insert ingressClassName into Ingress resources if it's missing.
# The ingress class name is passed as the first argument.
INGRESS_CLASS="$1"

awk -v ingress_class="$INGRESS_CLASS" '
  BEGIN { in_ingress = 0 }
  # Detect an Ingress resource
  /^kind:[[:space:]]*Ingress/ { in_ingress = 1 }
  {
    print $0
    # When in an Ingress, look for the spec: line
    if (in_ingress == 1 && $0 ~ /^spec:/) {
      # Grab the next line without printing it immediately
      getline nextLine
      # If the next line doesn’t already define ingressClassName, insert it
      if (nextLine !~ /ingressClassName:/) {
        print "  ingressClassName: " ingress_class
      }
      print nextLine
      # Reset the flag so we only patch once per resource
      in_ingress = 0
      next
    }
  }
'