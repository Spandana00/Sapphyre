#!/bin/bash
# Sapphyre Manual Pipeline Script
# Usage: bash run_pipeline.sh <dataset_folder> <genome_filename> <orthoset>
# Example: bash run_pipeline.sh datasets/my_run GCA_047371185.1_Nacu_1.0_genomic.fa ORGRv3

DATASET=$1
GENOME=$2
ORTHOSET=${3:-ORGRv3}
WORKSPACE=~/sapphyre-workspace
ORTHOSET_DIR=$WORKSPACE/orthosets

if [ -z "$DATASET" ] || [ -z "$GENOME" ]; then
    echo "Usage: bash run_pipeline.sh <dataset_folder> <genome_filename> [orthoset]"
    echo "Example: bash run_pipeline.sh datasets/my_run GCA_047371185.1_Nacu_1.0_genomic.fa ORGRv3"
    exit 1
fi

cd $WORKSPACE

echo "=== Step 1: Prepare ==="
python3 -m sapphyre -v -p 8 prepare $DATASET -ovw || { echo "Prepare failed"; exit 1; }

echo "=== Step 2: Diamond ==="
python3 -m sapphyre -v -p 8 -os $ORTHOSET -oi $ORTHOSET_DIR \
    diamond $DATASET/$GENOME -ovw || { echo "Diamond failed"; exit 1; }

echo "=== Step 3: Hmmsearch ==="
python3 -m sapphyre -v -p 8 -os $ORTHOSET -oi $ORTHOSET_DIR \
    hmmsearch $DATASET/$GENOME -ovw || { echo "Hmmsearch failed"; exit 1; }

echo "=== Step 4: Reporter ==="
python3 -m sapphyre -v -p 8 -os $ORTHOSET -oi $ORTHOSET_DIR -gfm multi \
    reporter $DATASET/$GENOME || { echo "Reporter failed"; exit 1; }

echo "=== Step 5: Align ==="
python3 -m sapphyre -v -p 8 -os $ORTHOSET -oi $ORTHOSET_DIR -gfm multi \
    align $DATASET/$GENOME || { echo "Align failed"; exit 1; }

echo "=== Step 6: Flexcull ==="
python3 -m sapphyre -v -p 8 -os $ORTHOSET -oi $ORTHOSET_DIR -gfm multi \
    flexcull $DATASET/$GENOME || { echo "Flexcull failed"; exit 1; }

echo "=== Step 7: Outlier ==="
python3 -m sapphyre -v -p 8 -os $ORTHOSET -oi $ORTHOSET_DIR -gfm multi \
    outlier $DATASET/$GENOME || { echo "Outlier failed"; exit 1; }

echo ""
echo "=== Pipeline complete! ==="
echo "Output files are in: $WORKSPACE/$DATASET/$GENOME/$ORTHOSET/iteration1/"
