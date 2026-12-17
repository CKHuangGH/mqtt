time=$1
scenario=$2
broker=${scenario##*_}

mkdir -p results
mkdir -p results/log
mkdir -p results/oom
mkdir -p results/brokerlog

kubectl describe pod runnermqtt{1,2,3,4,5} > results/pod_describe.txt 2>&1
kubectl describe pod -l app="$broker" >> results/pod_describe.txt 2>&1

for i in {1..5}; do
  pod="collector${i}"

  kubectl run "$pod" --image=busybox:latest --restart=Never \
    --overrides="{
      \"spec\": {
        \"nodeSelector\": {\"worker\": \"$((i+1))\"},
        \"containers\": [{
          \"name\": \"$pod\",
          \"image\": \"busybox:latest\",
          \"imagePullPolicy\": \"IfNotPresent\",
          \"command\": [\"sleep\", \"7200\"],
          \"volumeMounts\": [{
            \"name\": \"shared\",
            \"mountPath\": \"/data\",
            \"readOnly\": true
          }]
        }],
        \"volumes\": [{
          \"name\": \"shared\",
          \"persistentVolumeClaim\": {
            \"claimName\": \"runnermqtt${i}-shared-pvc\"
          }
        }]
      }
    }"

  kubectl wait --for=condition=Ready pod/"$pod" --timeout=3750s
  sleep 60
  mkdir -p "results/log/runner${i}"; kubectl exec "$pod" -- sh -c 'tar cf - -C /data/logs . | gzip -9' | tar xzf - -C "results/log/runner${i}"
  mkdir -p "results/runner${i}"; kubectl exec "$pod" -- sh -c 'tar cf - -C /data/out . | gzip -9' | tar xzf - -C "results/runner${i}"
  sleep 10
  kubectl delete pod "$pod"
  sleep 10
done

pod="collectorbroker"

kubectl run "$pod" --image=busybox:latest --restart=Never \
  --overrides="{
    \"spec\": {
      \"nodeSelector\": {\"worker\": \"1\"},
      \"containers\": [{
        \"name\": \"$pod\",
        \"image\": \"busybox:latest\",
        \"imagePullPolicy\": \"IfNotPresent\",
        \"command\": [\"sleep\", \"7200\"],
        \"volumeMounts\": [{
          \"name\": \"shared\",
          \"mountPath\": \"/data\",
          \"readOnly\": true
        }]
      }],
      \"volumes\": [{
        \"name\": \"shared\",
        \"persistentVolumeClaim\": {
          \"claimName\": \"${broker}-pvc\"
        }
      }]
    }
  }"

kubectl wait --for=condition=Ready pod/"$pod" --timeout=3750s

kubectl exec "$pod" -- sh -c 'tar cf - -C /data . | gzip -9' | tar xzf - -C "results/brokerlog"

sleep 10
kubectl delete pod "$pod"
sleep 10

echo "==== kubectl get pod -o wide ====" >> results/cluster_info.txt
kubectl get pod -o wide >> results/cluster_info.txt

echo -e "\n==== kubectl get node -o wide ====" >> results/cluster_info.txt
kubectl get node -o wide >> results/cluster_info.txt

echo -e "\n==== kubectl describe node ====" >> results/cluster_info.txt
kubectl describe node >> results/cluster_info.txt

echo -e "\n==== kubectl get svc -o wide ====" >> results/cluster_info.txt
kubectl get svc -o wide >> results/cluster_info.txt

echo -e "\n==== kubectl get pvc -o wide ====" >> results/cluster_info.txt
kubectl get pvc -o wide >> results/cluster_info.txt

sleep 5

NAMESPACE="default"
LINES=-1   # Fetch all available logs

OUT_DIR="./results/pod_logs"
mkdir -p "$OUT_DIR"

# Get all Pod names in the namespace
PODS=$(kubectl get pods -n $NAMESPACE --no-headers -o custom-columns=":metadata.name")

for pod in $PODS; do
    echo "Fetching logs from $pod ..."
    # Fetch current container logs
    kubectl logs -n "$NAMESPACE" --timestamps --tail="$LINES" "$pod" > "$OUT_DIR/${pod}.log" 2>&1
done

sudo systemctl status chrony >> results/chrony.txt
echo "=====Control Plane=====" >> results/chrony.txt
chronyc tracking >> results/chrony.txt

while IFS= read -r ip_address; do
  echo "===== $ip_address =====" >> results/chrony.txt
  ssh -n -o StrictHostKeyChecking=no -o ConnectTimeout=10 root@"$ip_address" chronyc tracking >> results/chrony.txt
  ssh -n -o StrictHostKeyChecking=no -o ConnectTimeout=10 root@"$ip_address" sudo systemctl status chrony >> results/chrony.txt
  ssh -n -o StrictHostKeyChecking=no -o ConnectTimeout=10 root@"$ip_address" "journalctl -k -b --utc --no-pager | grep -Ei 'oom|out of memory|killed process'" > "results/oom/oom-${ip_address}.txt" 2>&1
done < node_ip_workers

sleep 5

ssh -o StrictHostKeyChecking=no chuang@172.16.111.106 "mkdir -p /home/chuang/${scenario}/"
tar -I 'gzip -9' -cf "results-$time.tar.gz" -C results .
scp -o StrictHostKeyChecking=no results-$time.tar.gz chuang@172.16.111.106:/home/chuang/${scenario}/
ssh -o StrictHostKeyChecking=no chuang@172.16.111.106 "mkdir -p /home/chuang/${scenario}/$time/deployment_files/"
scp -o StrictHostKeyChecking=no ./runner1-deployment.yaml chuang@172.16.111.106:/home/chuang/${scenario}/$time/deployment_files/runner1-deployment.yaml
scp -o StrictHostKeyChecking=no ./runner2-deployment.yaml chuang@172.16.111.106:/home/chuang/${scenario}/$time/deployment_files/runner2-deployment.yaml
scp -o StrictHostKeyChecking=no ./runner3-deployment.yaml chuang@172.16.111.106:/home/chuang/${scenario}/$time/deployment_files/runner3-deployment.yaml
scp -o StrictHostKeyChecking=no ./runner4-deployment.yaml chuang@172.16.111.106:/home/chuang/${scenario}/$time/deployment_files/runner4-deployment.yaml
scp -o StrictHostKeyChecking=no ./runner5-deployment.yaml chuang@172.16.111.106:/home/chuang/${scenario}/$time/deployment_files/runner5-deployment.yaml
scp -o StrictHostKeyChecking=no ./${broker}-deployment.yaml chuang@172.16.111.106:/home/chuang/${scenario}/$time/deployment_files/${broker}-deployment.yaml

sleep 5

rm -rf results/
rm -rf results-$time.tar.gz