#!/bin/bash

# Execute the script in directories 01 through 12
for i in 01 02 03 04 05 06 07 08 09 10 11 12; do
    echo ">>> Entering $i"
    cd "$i" || exit 1

    if [ -x "./03_del.sh" ]; then
        ./03_del.sh &
        echo "    Started ./03_del.sh in background (PID $!)"
    else
        echo "    Skipped: ./03_del.sh not found or not executable in $i"
    fi

    cd ..
done

echo "Waiting for all background jobs to finish..."
wait
echo "All ./03_del.sh scripts finished."