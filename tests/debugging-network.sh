#!/bin/bash

set -e

# Commands to debug network issues

rm -rf /tmp/debug_capture2
mkdir -p /tmp/debug_capture2

tcpdump -i any -n -vvv "host 34.130.9.49" -w /tmp/debug_capture2/keycloak_traffic.pcap &
tcpdump -i any -n port 53 -vvv -w /tmp/debug_capture2/dns_traffic.pcap &
tcpdump -i lo -n -vvv -w /tmp/debug_capture2/linkerd_traffic.pcap &

ip route get 34.130.9.49 > /tmp/debug_capture2/routing_info.txt

netstat -tunapl > /tmp/debug_capture2/initial_connections.txt

while true; do echo "=== $(date) ===" >> /tmp/debug_capture2/connection_monitor.txt; netstat -tunapl | grep -E '(ESTABLISHED|SYN_SENT|LISTEN)' >> /tmp/debug_capture2/connection_monitor.txt; sleep 0.5; done &

curl -vvv https://login.kubert.tekstackapps.com > /tmp/debug_capture2/curl_output.txt 2>&1

ss -anp | grep -E '(34.130.9.49|127.0.0.1:4140)' > /tmp/debug_capture2/post_curl_connections.txt

for job in $(jobs -p); do kill $job; done

tcpdump -r /tmp/debug_capture2/keycloak_traffic.pcap
tcpdump -r /tmp/debug_capture2/linkerd_traffic.pcap 
tcpdump -r /tmp/debug_capture2/dns_traffic.pcap