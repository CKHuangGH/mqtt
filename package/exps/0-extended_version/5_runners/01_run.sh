#!/bin/bash
set -e

for scenario in $(cat scenarios.txt); do

    for i in {1..5}; do
        sed -i "/- name: SCENARIO/{n;s|value:.*|value: $scenario|;}" runner${i}-deployment.yaml
    done

    for ((times=0; times<7; times++)); do

        echo "$scenario - Run $times"

        kubectl apply -f runner-service.yaml
        sleep 2

        for i in {1..5}; do
            kubectl apply -f runner${i}-deployment.yaml
            sleep 2
        done

        sleep 900

        bash pull.sh "$times" "$scenario"

        kubectl delete -f runner-service.yaml

        for i in {1..5}; do
            kubectl delete -f runner${i}-deployment.yaml
        done

        sleep 60
    done
done