time=$1
scenario=$2

mkdir -p results
mkdir -p results/log
mkdir -p results/oom

kubectl describe pod runnerdds{1,2,3,4,5} > results/pod_describe.txt 2>&1

pids=()

for i in {1..5}; do
(
  pod="collector${i}"

  if kubectl run "$pod" --image=busybox:latest --restart=Never \
    --overrides="{
      \"spec\": {
        \"nodeSelector\": {\"worker\": \"$((i+1))\"},
        \"containers\": [{
          \"name\": \"$pod\",
          \"image\": \"busybox:latest\",
          \"imagePullPolicy\": \"IfNotPresent\",
          \"command\": [\"sh\", \"-c\", \"while true; do sleep 3750; done\"],
          \"volumeMounts\": [{
            \"name\": \"shared\",
            \"mountPath\": \"/data\",
            \"readOnly\": true
          }]
        }],
        \"volumes\": [{
          \"name\": \"shared\",
          \"persistentVolumeClaim\": {
            \"claimName\": \"runnerdds${i}-shared-pvc\"
          }
        }]
      }
    }" &&
    kubectl wait --for=condition=Ready pod/"$pod" --timeout=5400s; then

    if timeout -k 10s 3750s kubectl cp --retries=5 \
      "$pod":/data/logs "results/log/runner${i}"; then
      echo "[SUCCESS] $pod: logs copied" >> results/cluster_info.txt
    else
      echo "[FAILED] $pod: logs copy failed" >> results/cluster_info.txt
    fi

    if timeout -k 10s 3750s kubectl cp --retries=5 \
      "$pod":/data/out "results/runner${i}"; then
      echo "[SUCCESS] $pod: out copied" >> results/cluster_info.txt
    else
      echo "[FAILED] $pod: out copy failed" >> results/cluster_info.txt
    fi

  else
    echo "[FAILED] $pod: Pod creation or readiness" >> results/cluster_info.txt
  fi

  kubectl delete pod "$pod" --ignore-not-found=true --timeout=60s || true

) &

  pids+=("$!")
done

for pid in "${pids[@]}"; do
  wait "$pid" || true
done

echo "All collection tasks finished." >> results/cluster_info.txt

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
rm -rf results/