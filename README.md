# Sapphyre Genomic Pipeline — Step-by-Step Guide

A practical guide for running the [Sapphyre](https://test.pypi.org/project/sapphyre/) pipeline manually against insect genomes for chemosensory receptor gene annotation. Covers installation, workspace setup, per-genome pipeline execution, output structure, known bugs and workarounds, and the web portal. Tested with Sapphyre 0.9.5 on Ubuntu 24, against the ORGRv3 orthoset.

---

## Table of Contents

1. [Requirements](#requirements)
2. [Installation](#installation)
3. [Workspace Setup](#workspace-setup)
4. [Running the Pipeline (Manual — Recommended)](#running-the-pipeline-manual--recommended)
5. [Output Structure](#output-structure)
6. [Collecting Output Files](#collecting-output-files)
7. [Cross-Taxon Workflow: reconcile and finalize (Sapphyre 0.9.6+)](#cross-taxon-workflow-reconcile-and-finalize-sapphyre-096)
8. [Web Portal](#web-portal)
9. [Known Bugs and Workarounds](#known-bugs-and-workarounds)
10. [Tools and Software Versions](#tools-and-software-versions)

---

## Requirements

- Ubuntu 22/24 (tested on Ubuntu 24)
- Python 3.10
- pip / pip3
- Diamond 2.1.9 (the apt version 2.0.14 is too old — see [Known Bugs](#known-bugs-and-workarounds))
- BATH 2.0 (for bathsearch, used by hmmsearch step)
- At least one orthoset (e.g. ORGRv3) in your orthosets directory
- Genome input file in `.fa` or `.fna` format

---

## Installation

### 1. Install Sapphyre from test.pypi

```bash
pip install --index-url https://test.pypi.org/simple/ --extra-index-url https://pypi.org/simple/ sapphyre
```

To upgrade to the latest version:

```bash
pip install --index-url https://test.pypi.org/simple/ --extra-index-url https://pypi.org/simple/ --upgrade sapphyre
```

> **Important:** After every upgrade, recheck whether known bug patches (see below) have been overwritten and need to be reapplied.

### 2. Install Diamond 2.1.9

Do not use the apt version — it is too old to produce hits against current orthoset databases.

```bash
# Download and install Diamond 2.1.9 from GitHub
wget https://github.com/bbuchfink/diamond/releases/download/v2.1.9/diamond-linux64.tar.gz
tar xzf diamond-linux64.tar.gz
sudo mv diamond /usr/local/bin/diamond
diamond --version  # should show v2.1.9
```

### 3. Install BATH 2.0

BATH is required for the `hmmsearch` step (bathsearch). Follow installation instructions at the BATH repository and ensure `bathsearch` is on your PATH.

---

## Workspace Setup

Create a consistent workspace directory structure. All pipeline commands below assume this layout:

```
~/sapphyre-workspace/
├── orthosets/
│   └── ORGRv3/          ← orthoset library (diamond DB, HMM profiles, reference seqs)
├── datasets/
│   └── <dataset_hash>/  ← one folder per genome run (created by portal or manually)
│       └── <genome>.fna ← your input genome file
└── genomes/             ← optional: store original genome downloads here
```

### Creating the workspace

```bash
mkdir -p ~/sapphyre-workspace/orthosets
mkdir -p ~/sapphyre-workspace/datasets
mkdir -p ~/sapphyre-workspace/genomes
cd ~/sapphyre-workspace
```

### Adding your genome

Place your input genome FASTA file inside a dataset folder. The folder name can be anything (the portal auto-generates a hash; for manual runs, choose a meaningful name):

```bash
mkdir -p ~/sapphyre-workspace/datasets/my_genome_run
cp /path/to/GCA_047371185.1_Nacu_1.0_genomic.fna ~/sapphyre-workspace/datasets/my_genome_run/
```

---

## Running the Pipeline (Manual — Recommended)

> **Why manual?** The `auto` command in Sapphyre 0.9.5 silently skips all steps after `prepare` due to a path mismatch bug (see [Known Bugs](#known-bugs-and-workarounds)). Running each step individually is reliable and gives you clear output at every stage.

All commands below must be run from `~/sapphyre-workspace/`. The input path changes after `prepare` — this is critical.

### Step 1 — Prepare

Indexes the genome into a RocksDB sequence database. Takes the **dataset folder** as input.

```bash
cd ~/sapphyre-workspace
python3 -m sapphyre -v -p 8 prepare datasets/my_genome_run -ovw
```

Expected output: `Inserted N sequences`, `Finished! Took Xs overall.`

After this step, Sapphyre creates a subfolder named after your genome file:
```
datasets/my_genome_run/GCA_047371185.1_Nacu_1.0_genomic.fa/
```

**All subsequent steps use this genome subfolder as input, not the parent dataset folder.**

---

### Step 2 — Diamond

Runs protein homology search against the orthoset database.

```bash
python3 -m sapphyre -v -p 8 -os ORGRv3 -oi ~/sapphyre-workspace/orthosets \
    diamond datasets/my_genome_run/GCA_047371185.1_Nacu_1.0_genomic.fa -ovw
```

Expected output: `Wrote N results after 0 kicks.`

---

### Step 3 — Hmmsearch

Runs BATH profile HMM search on diamond hits.

```bash
python3 -m sapphyre -v -p 8 -os ORGRv3 -oi ~/sapphyre-workspace/orthosets \
    hmmsearch datasets/my_genome_run/GCA_047371185.1_Nacu_1.0_genomic.fa -ovw
```

Expected output: `Found N genes with diamond hits`, `Wrote N hmmsearch hits across N genes`

---

### Step 4 — Reporter

Pulls reciprocal hmmer hits, assigns genomic coordinates, and writes per-gene sequence files. Note: does not accept `-ovw`.

```bash
python3 -m sapphyre -v -p 8 -os ORGRv3 -oi ~/sapphyre-workspace/orthosets -gfm multi \
    reporter datasets/my_genome_run/GCA_047371185.1_Nacu_1.0_genomic.fa
```

Expected output: `Found N sequences.` Creates `ORGRv3/iteration1/aa/`, `nt/`, `coords/` folders.

---

### Step 5 — Align

Aligns candidate sequences against reference alignment. Note: does not accept `-ovw`.

```bash
python3 -m sapphyre -v -p 8 -os ORGRv3 -oi ~/sapphyre-workspace/orthosets -gfm multi \
    align datasets/my_genome_run/GCA_047371185.1_Nacu_1.0_genomic.fa
```

Expected output: `Done! Took Xs.` Creates `ORGRv3/iteration1/align/aa/` and `align/nt/`.

---

### Step 6 — Flexcull

Trims alignments by culling poorly-aligned columns.

```bash
python3 -m sapphyre -v -p 8 -os ORGRv3 -oi ~/sapphyre-workspace/orthosets -gfm multi \
    flexcull datasets/my_genome_run/GCA_047371185.1_Nacu_1.0_genomic.fa
```

Expected output: `Done! Took Xs.` Creates `ORGRv3/iteration1/trimmed/aa/` and `trimmed/nt/`.

---

### Step 7 — Outlier

Detects and resolves ambiguous regions, recovers missing exons via ExonFinder, and tags pseudogenes.

```bash
python3 -m sapphyre -v -p 8 -os ORGRv3 -oi ~/sapphyre-workspace/orthosets -gfm multi \
    outlier datasets/my_genome_run/GCA_047371185.1_Nacu_1.0_genomic.fa
```

Expected output: `N ambiguous loci found`, ExonFinder recovery stats, pseudogene detection results. Creates `ORGRv3/iteration1/outlier/` with `exonfinder/` and `resolve/` subfolders.

---

### Running all steps at once (one paste)

Once you have confirmed this works for your dataset, you can chain all 7 steps with `&&` so each only runs if the previous succeeded:

```bash
cd ~/sapphyre-workspace && \
python3 -m sapphyre -v -p 8 prepare datasets/my_genome_run -ovw && \
python3 -m sapphyre -v -p 8 -os ORGRv3 -oi ~/sapphyre-workspace/orthosets \
    diamond datasets/my_genome_run/GCA_047371185.1_Nacu_1.0_genomic.fa -ovw && \
python3 -m sapphyre -v -p 8 -os ORGRv3 -oi ~/sapphyre-workspace/orthosets \
    hmmsearch datasets/my_genome_run/GCA_047371185.1_Nacu_1.0_genomic.fa -ovw && \
python3 -m sapphyre -v -p 8 -os ORGRv3 -oi ~/sapphyre-workspace/orthosets -gfm multi \
    reporter datasets/my_genome_run/GCA_047371185.1_Nacu_1.0_genomic.fa && \
python3 -m sapphyre -v -p 8 -os ORGRv3 -oi ~/sapphyre-workspace/orthosets -gfm multi \
    align datasets/my_genome_run/GCA_047371185.1_Nacu_1.0_genomic.fa && \
python3 -m sapphyre -v -p 8 -os ORGRv3 -oi ~/sapphyre-workspace/orthosets -gfm multi \
    flexcull datasets/my_genome_run/GCA_047371185.1_Nacu_1.0_genomic.fa && \
python3 -m sapphyre -v -p 8 -os ORGRv3 -oi ~/sapphyre-workspace/orthosets -gfm multi \
    outlier datasets/my_genome_run/GCA_047371185.1_Nacu_1.0_genomic.fa
```

Replace `my_genome_run` and `GCA_047371185.1_Nacu_1.0_genomic.fa` with your actual dataset folder and genome filename.

---

## Output Structure

After a successful run, your genome subfolder will contain:

```
datasets/my_genome_run/GCA_047371185.1_Nacu_1.0_genomic.fa/
└── ORGRv3/
    └── iteration1/
        ├── aa/                        ← per-gene amino acid FASTA (reporter output)
        ├── nt/                        ← per-gene nucleotide FASTA (reporter output)
        ├── coords/
        │   └── ORGRv3_coords.gff      ← initial GFF3 coordinates
        ├── align/
        │   ├── aa/                    ← aligned amino acid FASTA
        │   └── nt/                    ← aligned nucleotide FASTA
        ├── trimmed/
        │   ├── aa/                    ← flexcull-trimmed amino acid FASTA
        │   └── nt/                    ← flexcull-trimmed nucleotide FASTA
        ├── outlier/
        │   ├── exonfinder/
        │   │   ├── aa/
        │   │   ├── nt/
        │   │   ├── ORGRv3_exonfinder_coords.gff   ← GFF3 after exon recovery
        │   │   ├── exonfinder_clusters.csv
        │   │   └── pseudogene_results.csv
        │   └── resolve/
        │       ├── aa/                ← FINAL cleaned amino acid alignments
        │       ├── nt/                ← FINAL cleaned nucleotide alignments
        │       ├── ORGRv3_resolve_coords.gff       ← FINAL GFF3 (use this one)
        │       └── resolve_clusters.csv
        ├── diamond/
        ├── hmmsearch/
        └── logs/
```

**For Geneious annotation work, use:**
- `outlier/resolve/ORGRv3_resolve_coords.gff` — final resolved coordinates
- `outlier/resolve/aa/` — final cleaned amino acid alignments per gene
- `outlier/resolve/nt/` — final cleaned nucleotide alignments per gene

> **Note on reference sequences:** Headers ending in `|.` are pass-1 reference sequences used to guide alignment — they are not real hits from your genome. Filter them from final output with:
> ```bash
> awk '/^>/{p=!/\|\.$/ } p' your_file.fa > filtered.fa
> ```

---

## Collecting Output Files

To copy all final output files (decompressed) to a single folder on your Desktop for use in Geneious:

```bash
GENOME_DIR=~/sapphyre-workspace/datasets/my_genome_run/GCA_047371185.1_Nacu_1.0_genomic.fa/ORGRv3/iteration1
OUTPUT_DIR=~/Desktop/MySpecies_ORGRv3_output

mkdir -p $OUTPUT_DIR/gff $OUTPUT_DIR/resolve_aa $OUTPUT_DIR/resolve_nt \
         $OUTPUT_DIR/trimmed_aa $OUTPUT_DIR/trimmed_nt

# GFF3 and CSV files
cp $GENOME_DIR/coords/ORGRv3_coords.gff $OUTPUT_DIR/gff/
cp $GENOME_DIR/outlier/exonfinder/ORGRv3_exonfinder_coords.gff $OUTPUT_DIR/gff/
cp $GENOME_DIR/outlier/resolve/ORGRv3_resolve_coords.gff $OUTPUT_DIR/gff/
cp $GENOME_DIR/outlier/resolve/resolve_clusters.csv $OUTPUT_DIR/gff/
cp $GENOME_DIR/outlier/exonfinder/pseudogene_results.csv $OUTPUT_DIR/gff/
cp $GENOME_DIR/outlier/exonfinder/exonfinder_clusters.csv $OUTPUT_DIR/gff/

# Decompress final alignments
for f in $GENOME_DIR/outlier/resolve/aa/*.fa.gz; do
    gunzip -c "$f" > $OUTPUT_DIR/resolve_aa/$(basename "$f" .gz)
done
for f in $GENOME_DIR/outlier/resolve/nt/*.fa.gz; do
    gunzip -c "$f" > $OUTPUT_DIR/resolve_nt/$(basename "$f" .gz)
done
for f in $GENOME_DIR/trimmed/aa/*.fa.gz; do
    gunzip -c "$f" > $OUTPUT_DIR/trimmed_aa/$(basename "$f" .gz)
done
for f in $GENOME_DIR/trimmed/nt/*.fa.gz; do
    gunzip -c "$f" > $OUTPUT_DIR/trimmed_nt/$(basename "$f" .gz)
done

echo "Done. Files are in $OUTPUT_DIR"
```

---

## Cross-Taxon Workflow: reconcile and finalize (Sapphyre 0.9.6+)

> **Status: Pending Sapphyre 0.9.6 release on test.pypi.**
> The `reconcile` and `finalize` commands are available in 0.9.6 and above. This section will be completed once 0.9.6 is available and tested.

These commands are used after running the per-genome pipeline (steps 1–7 above) on multiple taxa, and enable cross-taxon pooling and final output cleaning.

### reconcile

Pools sequences across multiple taxon datasets, groups them by gene, performs combined realignment, and outputs final GFF files.

```bash
# Command structure (0.9.6+):
python3 -m sapphyre -v -p 8 -os ORGRv3 -gfm multi reconcile <input_dir> -o <output_dir>
```

### finalize

Renames machine-generated labels to real taxon names, removes reference sequences, and strips alignment gaps for clean final output.

```bash
# Command structure (0.9.6+):
python3 -m sapphyre -v -p 8 -os ORGRv3 -gfm multi -r -cs -sg finalize <reconcile_output_dir>
```

This section will be updated with exact flags, expected output, and verified example commands once 0.9.6 is tested.

---

## Web Portal

A Flask-based web portal is available for running the pipeline through a browser interface without using the terminal directly.

### Accessing the portal

The portal runs as a systemd service on port 5000:

```
http://172.17.234.47:5000
```

### Checking portal status

```bash
sudo systemctl status sapphyre-portal
```

### Starting / restarting the portal

```bash
sudo systemctl restart sapphyre-portal
```

### Portal location

```
~/sapphyre-portal/
├── app.py           ← Flask application
└── templates/
    └── index.html
```

### Known portal limitations (0.9.5)

The portal's progress tracker incorrectly reports 100% completion even when the pipeline has silently stopped after `prepare`. This is a consequence of the `auto` command bug described below — the portal calls `auto` internally, which fails silently. **Always verify actual output files on disk rather than trusting the portal's progress display.** Use the manual pipeline steps described in this guide instead.

---

## Known Bugs and Workarounds

### Bug 1: `auto` command silently skips all steps after `prepare` (Sapphyre 0.9.5)

**Symptom:** Running `auto --iterate N` completes prepare (real output written, takes ~10s) but then prints `Executing: Diamond`, `Executing: Hmmsearch`, etc. in rapid succession with `Took 0.00s overall` for each — no real work done, no output files created.

**Root cause:** After `prepare` runs, it creates a genome-named subfolder inside the dataset folder (e.g. `datasets/6e643064/GCA_047371185.1_Nacu_1.0_genomic.fa/`). The `auto.py` internal loop builds input paths for subsequent steps using a glob pattern that points at the parent dataset folder, not the genome subfolder where `sequences/nt/` actually lives. Diamond and later steps receive an empty or wrong input, exit instantly with no error, and the loop continues — giving the false appearance of success.

**Workaround:** Run each pipeline step manually, using the genome subfolder path (not the parent dataset folder) as input for all steps after `prepare`. See [Running the Pipeline](#running-the-pipeline-manual--recommended) above.

**Status:** Bug present in 0.9.5. Expected to be addressed in a future release.

---

### Bug 2: Diamond apt version too old (Diamond 2.0.14)

**Symptom:** Diamond runs but produces zero hits against ORGRv3 or other current orthoset databases.

**Root cause:** `apt install diamond-aligner` installs Diamond 2.0.14, which is incompatible with current database formats used by Sapphyre orthosets.

**Fix:** Install Diamond 2.1.9 directly from GitHub (see [Installation](#installation)).

---

### Bug 3: `[1:]` slice bug in `auto.py` (fixed in 0.9.5, re-check after upgrades)

**Symptom:** Steps after `prepare` silently skip when using single-component relative paths as input (e.g. `genomes` instead of `./genomes/myfile.fa`).

**Root cause:** A `[1:]` slice on `os.path.normpath(input_path).split(os.sep)` strips the first path component, producing an empty or incorrect glob pattern.

**Fix (if present in your installed version):**
```bash
# Check if the bug is present
grep -n "split(os.sep)" ~/.local/lib/python3.10/site-packages/sapphyre/auto.py

# If the line shows [1:], apply the fix:
sed -i 's/\.split(os\.sep)\[1:\]/.split(os.sep)/' \
    ~/.local/lib/python3.10/site-packages/sapphyre/auto.py
```

> **Note:** This fix must be reapplied after every `pip install --upgrade sapphyre`.

---

### Bug 4: Reference sequences in output (headers ending in `|.`)

**Symptom:** Output FASTA files contain sequences with headers ending in `|.` — these are not hits from your genome.

**Explanation:** Headers ending in `|.` are pass-1 reference sequences used to guide the alignment. They are expected but should be filtered from final annotation output.

**Fix:**
```bash
awk '/^>/{p=!/\|\.$/ } p' input.fa > filtered_output.fa
```

---

## Tools and Software Versions

| Tool | Version | Notes |
|------|---------|-------|
| Sapphyre | 0.9.5 | Installed via test.pypi |
| Diamond | 2.1.9 | From GitHub releases — do not use apt version |
| BATH | 2.0 | Required for bathsearch (hmmsearch step) |
| Python | 3.10 | System Python on Ubuntu 24 |
| Ubuntu | 24 | Tested environment |

---

## Orthosets Used

| Orthoset | Description |
|----------|-------------|
| ORGRv3 | Odorant receptor gene reference, version 3 |
| WaspOR | Wasp odorant receptor reference |
| RosaliaFunebrisOR | *Rosalia funebris* odorant receptor reference |

---

*Maintained by Spandana Bhat, Mitchell Lab. Pipeline developed by Kevin (Sapphyre). Questions about Sapphyre should be directed to the Sapphyre developer.*
