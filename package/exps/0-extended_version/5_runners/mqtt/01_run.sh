#!/bin/bash

for broker in $(tr -d '\r' < brokers.txt); do

    for scenario in $(tr -d '\r' < scenarios.txt); do

        for i in {1..5}; do
            sed -i "/- name: SCENARIO/{n;s|value:.*|value: $scenario|;}" runner${i}-deployment.yaml
            sed -i "/- name: BROKER_HOST/{n;s|value:.*|value: $broker|;}" runner${i}-deployment.yaml
        done

        for ((times=0; times<7; times++)); do

            echo "$broker - $scenario - Run $times"

            kubectl apply -f ${broker}-deployment.yaml

            kubectl wait --for=condition=Available \
                deployment/"$broker" --timeout=-1s || exit 1

            kubectl apply -f runner-service.yaml
            sleep 2

            for i in {1..5}; do
                kubectl apply -f runner${i}-deployment.yaml
                sleep 2
            done

            kubectl wait --for=jsonpath='{.status.containerStatuses[*].state.terminated}' \
                pod/runnermqtt{1,2,3,4,5} --timeout=3750s
				
			sleep 360

            bash pull.sh "$times" "${scenario}_${broker}"

            kubectl delete -f runner-service.yaml --ignore-not-found=true

            for i in {1..5}; do
                kubectl delete -f runner${i}-deployment.yaml --ignore-not-found=true
            done

            kubectl delete -f ${broker}-deployment.yaml --ignore-not-found=true

            sleep 60

        done
    done
done