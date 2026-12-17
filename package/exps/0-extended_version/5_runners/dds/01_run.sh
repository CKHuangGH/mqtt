#!/bin/bash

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

        kubectl wait --for=jsonpath='{.status.containerStatuses[*].state.terminated}' \
            pod/runnerdds{1,2,3,4,5} --timeout=3750s

		sleep 360
		  
        bash pull.sh "$times" "$scenario"

        kubectl delete -f runner-service.yaml --ignore-not-found=true

        for i in {1..5}; do
            kubectl delete -f runner${i}-deployment.yaml --ignore-not-found=true
        done

        sleep 60

    done
done