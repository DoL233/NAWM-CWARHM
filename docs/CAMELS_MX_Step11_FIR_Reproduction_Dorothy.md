# CAMELS-MX Step 11 on Alliance Fir: environment setup and troubleshooting

**Reproduction notes — 7–8 December 2026**
**Workflow:** NAWM-CWARHM-MX, `3c_spatial_attributes`
**Scope:** Step 11 environment, pilot testing, and full processing of 21 CAMELS-MX basins (distributed and lumped).
**Status (8 December 2026):** Step 11 processing completed for all 21 basins on Alliance Fir. All 21 Slurm array tasks completed successfully. The Pelletier attribute-name mismatch was corrected, and final consolidation and structural QA were completed for all basins. Final QA reported zero structural issues and 715,792 missing numeric cells. Remaining data-quality issues are documented in Section 18. The standalone environment installer was successfully tested in a new virtual environment using a prebuilt serial netCDF4 wheel. The MX_1023 dry run also passed.

## 1. Background and what was missing

The earlier CAMELS-MX preprocessing workflow (Steps 1–9) had already been run for 21 basins on Alliance Fir using the `nwam-fir` virtual environment. Step 11 is a separate spatial attribute extraction workflow, using `3c_spatial_attributes/run_multibasin_attributes.py`, which calls several geospatial modules under `3b_parameters`. It is run for distributed and lumped catchments and is expected to produce separate attribute CSV outputs. This step does **not** require rerunning Steps 1–9.

When attempting Step 11, the checked-out repository contained `load_nwam_step11.sh` referencing `$HOME/virtual-envs/nwam-fir-step11`, but that environment did not exist. I could not locate a corresponding **Step 11-specific installation script** in the repository files inspected. This does not establish that none exists on other branches or outside the checkout. `setup_nwam_fir.sh` was present, but it builds the earlier `nwam-fir` environment; `update_nwam_env.sh` and `create_nwam_parallel_env.sh` use an older Conda setup with paths under `/work/comphyd_lab`, not the Fir Step 11 virtual environment.

The initial attempt to activate the Step 11 environment failed:

```text
bash: /home/dor233/virtual-envs/nwam-fir-step11/bin/activate: No such file or directory
```

I then tried the existing `nwam-fir` environment to avoid creating another environment unnecessarily. Normal geospatial imports succeeded, but GDAL's NumPy array interface failed, making that environment unsuitable for this Step 11 workflow without further changes.

## 2. Why `nwam-fir` could not be reused unchanged

The original environment used Python 3.12.4 and NumPy 2.4.2 from `scipy-stack/2026a`, alongside GDAL 3.9.1. `from osgeo import gdal, osr` passed, but `from osgeo import gdal_array` and a `ReadAsArray()` test failed:

```text
A module that was compiled using NumPy 1.x cannot be run in NumPy 2.4.2
ImportError: numpy.core.multiarray failed to import
```

This was more than an optional import test. In the source checked during debugging, `3b_parameters/SOILGRIDS/2_extract_domain/extract_domain.py` calls `band.ReadAsArray()` around line 507. Thus a Step 11 path that reaches this code needs a working GDAL array extension. The problem was a binary compatibility issue between the Fir GDAL Python extension and NumPy 2.x, rather than a failure of `gdal.Open()` or the attribute extraction algorithm itself.

I chose not to downgrade NumPy inside the established `nwam-fir` environment, because it had already been used for the working Steps 1–9 workflow. The fix was isolated in a new virtual environment.

## 3. Create `nwam-fir-step11` and pin NumPy 1.26.4

Work was performed on an **allocated Fir compute node**, not on a login node. At the time, the repository was under:

```text
/project/6102189/dorolin/Github/NAWM-CWARHM-MX
```

The original, manually recorded setup began as follows:

```bash
cd /project/6102189/dorolin/Github/NAWM-CWARHM-MX
source load_nwam_fir.sh
deactivate
module load StdEnv/2023 python/3.12.4 scipy-stack/2026a gdal/3.9.1
virtualenv --no-download --system-site-packages "$HOME/virtual-envs/nwam-fir-step11"
source "$HOME/virtual-envs/nwam-fir-step11/bin/activate"
```

For future reproduction, load **all** required modules before activating the virtual environment, as described in Section 7. `--system-site-packages` is important because several packages, including pandas, come from Alliance's CVMFS modules rather than being installed locally in this new environment.

The default `scipy-stack/2026a` NumPy was 2.4.2. I found the older NumPy 1.26.4 wheel in the Alliance wheelhouse and installed it **inside the new virtual environment only**:

```bash
python -m pip install --no-index --no-deps \
  /cvmfs/soft.computecanada.ca/custom/python/wheelhouse/gentoo2023/generic/numpy-1.26.4+computecanada-cp312-cp312-linux_x86_64.whl
```

`pip` reported that the NumPy 2.4.2 installation was outside the new environment and installed NumPy 1.26.4 locally. Subsequent checks showed:

```text
NumPy: 1.26.4
NumPy path: /home/dor233/virtual-envs/nwam-fir-step11/lib/python3.12/site-packages/numpy/__init__.py
GDAL: 3090100
[[0. 0.]
 [0. 0.]]
GDAL array: PASS
```

The `ReadAsArray()` test confirmed that GDAL's Python array interface was now functional.

## 4. Install the missing Step 11 Python packages

The newly created environment initially lacked `geopandas`, `rasterio`, `rasterstats`, `netCDF4`, and `xarray`. Loading `python-build-bundle/2026a` and `libspatialindex/1.9.3` provided the associated Fir modules. The existing `scipy-stack/2026a` provided pandas 3.0.0 (Python 3.12 site-packages). A pandas arithmetic check passed with NumPy 1.26.4.

I first checked the resolver without installing anything:

```bash
python -m pip install --no-index --dry-run \
  'numpy<2' geopandas rasterio rasterstats netCDF4 xarray
```

The dry-run preserved NumPy 1.26.4. The packages were then installed using the same requirements:

```bash
python -m pip install --no-index \
  'numpy<2' geopandas rasterio rasterstats netCDF4 xarray
```

Versions subsequently observed in the successful environment:

| Package | Version or source |
|---|---|
| Python | 3.12.4 |
| NumPy | 1.26.4 (local virtual environment) |
| pandas | 3.0.0 (Fir `scipy-stack/2026a`) |
| GDAL | 3.9.1 (Fir module) |
| GeoPandas | 1.1.4 |
| Rasterio | 1.4.3 |
| Rasterstats | 0.19.0 (installed) |
| netCDF4 | 1.7.4, **serial build after replacement** |
| xarray | 2026.9.0 |
| pyproj | 3.7.2 (from dependency resolution) |

The wheelhouse resolver also installed Fiona, Pyogrio, Shapely, cftime, and other dependencies. It reported unrelated `poetry`/`virtualenv` and `findpython`/`platformdirs` dependency warnings. Those warnings were not the observed cause of the Step 11 failure; they should be revisited if a complete `pip check` is required for acceptance.

## 5. Why the initially installed netCDF4 failed under Slurm

The generic Alliance wheel for `netCDF4 1.7.4+computecanada` linked against MPI-enabled NetCDF/HDF5 and OpenMPI:

```text
netcdf-mpi/4.9.2/lib64/libnetcdf.so.19
hdf5-mpi/1.14.2/lib/libhdf5.so.310
openmpi/4.1.5/lib/libmpi.so.40
```

Without MPI preload, the Python import failed:

```text
ImportError: .../_netCDF4.cpython-312-x86_64-linux-gnu.so:
undefined symbol: ompi_mpi_info_null
```

Arman's Step 11 loader attempted to find `libmpi.so.40` with `ldd` and invoke Python with `LD_PRELOAD="$MPI_LIB"`. That did permit an interactive Python import and GDAL test to pass. However, an interactive Slurm step (`9053327.0`) was cancelled during `MPI_Init_thread`. The actual batch pilot `9061071_0` also failed before attribute extraction, with:

```text
The application appears to have been direct launched using "srun",
but OMPI was not built with SLURM's PMI support and therefore cannot execute.
An error occurred in MPI_Init_thread
```

The original Step 11 Slurm wrapper runs one Python process for each Slurm array index, and the inspected Python files did not show an explicit use of `mpi4py`, `MPI.*`, `mpirun`, or a parallel netCDF operation. **This does not prove that the entire broader NAWM-CWARHM workflow never needs MPI**; SUMMA/mizuRoute and other steps have separate requirements. It supports removing the *unneeded MPI-linked Python netCDF4 dependency from this Step 11 attribute-extraction runner*, subject to validation.

`mpirun` was never part of the Step 11 submission command. The issue was the MPI-linked native dependencies and their interaction with the Slurm environment, not an omitted `mpirun` command.

## 6. Replace MPI-linked netCDF4 with the existing serial wheel

The existing `nwam-fir` environment had a serial netCDF4 1.7.4 extension. `ldd` showed serial NetCDF/HDF5 under paths such as:

```text
.../Compiler/gcc12/netcdf/4.9.2/lib64/libnetcdf.so.19
.../Compiler/gcc12/hdf5/1.14.2/lib/libhdf5.so.310
```

The corresponding wheel produced previously by `setup_nwam_fir.sh` was available at:

```text
/scratch/dor233/nwam-netcdf4-build/wheels/netcdf4-1.7.4-cp312-cp312-linux_x86_64.whl
```

I reused this wheel rather than recompiling or modifying the established environment:

```bash
source "$HOME/virtual-envs/nwam-fir-step11/bin/activate"
python -m pip install --no-index --no-deps --force-reinstall \
  /scratch/dor233/nwam-netcdf4-build/wheels/netcdf4-1.7.4-cp312-cp312-linux_x86_64.whl
```

Installation succeeded and `LD_PRELOAD= ldd` showed serial NetCDF/HDF5 with no reported `libmpi.so` linkage. After loading the modules in the correct order, the full Python import and GDAL array test passed **without** MPI preload.

The `setup_nwam_step11_dorothy_env.sh` script requires a prebuilt serial netCDF4 wheel supplied as a command-line argument. It does not download or compile netCDF4. My successful reproduction reused the serial netCDF4 1.7.4 wheel previously built for the original Fir environment. The standalone Step 11 installer has not been tested from a clean environment.

## 7. Module order and the PROJ database

One confusing intermediate failure occurred when `module load scipy-stack/2026a` was called **after** activating the new virtual environment. Python then resolved differently: NumPy appeared as 2.4.2, pandas was loaded from a `python3.11` path, and GeoPandas was not found. This was a module/Python-path problem, not loss of the installed packages.

The sequence that restored the intended interpreter was:

```bash
module --force purge
module load StdEnv/2023 gcc/12.3
module load python/3.12.4 scipy-stack/2026a
module load gdal/3.9.1 mpi4py/4.0.3
module load python-build-bundle/2026a libspatialindex/1.9.3
source "$HOME/virtual-envs/nwam-fir-step11/bin/activate"
```

The final **serial** loader removes `mpi4py/4.0.3`; the important ordering remains **modules first, virtual environment last**. The successful interpreter/path check reported Python 3.12.4, local NumPy 1.26.4, and pandas 3.0.0 from the Python 3.12 Fir module.

Pyproj initially issued `UserWarning: pyproj unable to set PROJ database path`. I set:

```bash
export PROJ_DATA=/cvmfs/soft.computecanada.ca/easybuild/software/2023/x86-64-v3/Compiler/gcccore/proj/9.4.1/share/proj
```

A basic CRS conversion check passed:

```text
PROJ: EPSG:4326
Transform: (-11020629.588534083, 2154935.915085894)
PROJ: PASS
```

The GDAL 4.0 `UseExceptions()` future warning is separate from the binary compatibility issue; it did not prevent the test from passing.

## 8. Minimal changes to the two Step 11 Shell scripts

The initial changes were limited to the Step 11 environment loader and Slurm launcher. No spatial attribute extraction algorithms were modified. A separate column-name lookup correction was subsequently made in `consolidate_nwam_attributes.py`, as documented in Section 17. I made several intermediate changes by hand with `nano`; they are part of the troubleshooting history, not separate production algorithms.

**`load_nwam_step11.sh`** — load required Fir modules, safely deactivate an existing virtual environment, activate the separate Step 11 environment, set `PROJ_DATA`, and check imports. The relevant final content is:

```bash
module load StdEnv/2023 \
    python/3.12.4 \
    scipy-stack/2026a \
    gdal/3.9.1 \
    python-build-bundle/2026a \
    libspatialindex/1.9.3 || return 1

if [[ -n "${VIRTUAL_ENV:-}" ]] && declare -F deactivate >/dev/null; then
    deactivate
fi

source "$HOME/virtual-envs/nwam-fir-step11/bin/activate" || return 1
export PROJ_DATA=/cvmfs/soft.computecanada.ca/easybuild/software/2023/x86-64-v3/Compiler/gcccore/proj/9.4.1/share/proj

python -c 'import numpy, geopandas, rasterio, rasterstats, netCDF4, xarray; from osgeo import gdal_array' || return 1
echo 'STEP 11 ENVIRONMENT: PASS'
```

**`3c_spatial_attributes/run_multibasin_attributes_array.sh`** — remove only the `LD_PRELOAD="$NWAM_STEP11_MPI_LIB"` prefix and run the same Python program and arguments:

```bash
REPO_DIR="${SLURM_SUBMIT_DIR:?}"
source "$REPO_DIR/load_nwam_step11.sh"
cd "$REPO_DIR/3c_spatial_attributes"

python run_multibasin_attributes.py \
    --task-file "$TASK_FILE" \
    --index "${SLURM_ARRAY_TASK_ID:?}" \
    --execute \
    --with-worldclim
```

The Bash syntax checks (`bash -n`) passed, and `source load_nwam_step11.sh` printed `STEP 11 ENVIRONMENT: PASS` with NumPy 1.26.4. The complete script should retain its original `#!/bin/bash`, `#SBATCH` resource requests, `set -euo pipefail`, and `TASK_FILE` validation.

**Why some direct terminal attempts failed:** `$REPO_DIR` was not exported in the interactive shell when copying lines from the wrapper, and `$SLURM_ARRAY_TASK_ID` is only defined in an array job. An interactive `bash run_multibasin_attributes_array.sh` is not an equivalent test of the Slurm wrapper.

## 9. Step 11 pilot inputs and source configuration

The pilot task file was:

```text
3c_spatial_attributes/reports/MX_step11/MX_step11_pilot.txt
```

It contained one absolute path to `.../controls/control_MX_1023.txt`. The full task list had 21 entries. The `MX_1023` control had:

```text
attribute_processing_mode | both
attribute_include_worldclim | yes
attribute_resume_existing | yes
```

In addition to MERIT Hydro terrain data, the Step 11 control identified SoilGrids, Pelletier, GLHYMPS, HydroLAKES, forest height, GLCLU2019, LGRIP30, LAI, and WorldClim inputs. Their North America data paths had been adjusted from private Arman home-directory paths to shared `/project/rrg-mclark/datasets/NorthAmerica_geospatial/...` paths. A previous source-configuration preflight reported zero issues, but that is not a substitute for the final extraction test. Re-generating controls could overwrite the corrected shared paths, so preserve the reviewed Step 11 controls.

The job launcher resolves the repository using `SLURM_SUBMIT_DIR`; therefore submit from the repository root. Fir required an explicit allocation because multiple accounts were available. The corrected pilot command was:

```bash
cd /project/6102189/dorolin/Github/NAWM-CWARHM-MX
export CWARHM_ROOT="$(pwd -P)"
export STEP11_PILOT="$CWARHM_ROOT/3c_spatial_attributes/reports/MX_step11/MX_step11_pilot.txt"
mkdir -p 3c_spatial_attributes/slurm_logs

sbatch \
  --job-name=mx_attributes_pilot \
  --array=0 \
  --account=rrg-alpie_cpu \
  --output="$CWARHM_ROOT/3c_spatial_attributes/slurm_logs/attributes_%A_%a.out" \
  --error="$CWARHM_ROOT/3c_spatial_attributes/slurm_logs/attributes_%A_%a.err" \
  3c_spatial_attributes/run_multibasin_attributes_array.sh \
  "$STEP11_PILOT"
```

The wrapper requested 4 CPUs, 64 GB memory and 12 hours per task. For reproducibility, check each job's output rather than rerunning completed calculations.

## 10. Jobs, results and limits of verification

| Job or test | Observed result | Interpretation |
|---|---|---|
| `9053327.0` interactive Slurm step | Cancelled after `MPI_Init_thread` error | MPI initialization problem while using the MPI-linked environment |
| `9061071_0` first batch pilot | FAILED, OpenMPI/Slurm PMI error | Failed before spatial extraction began |
| NumPy 1.26.4 + GDAL `ReadAsArray()` | PASS | Corrected GDAL/NumPy binary compatibility |
| MPI-linked netCDF4 with `LD_PRELOAD` | Interactive Python test PASS | Not sufficient for Slurm execution |
| Serial netCDF4 linkage | No MPI linkage reported by `ldd` | Reused wheel from the earlier Fir environment |
| Serial Python imports + `ReadAsArray()` | PASS | Required package combination available |
| PROJ EPSG:4326 to 3857 | PASS | Basic CRS transformation works |
| Updated `load_nwam_step11.sh` | PASS | Environment loader succeeds interactively |
| `9063058_0` second batch pilot | **COMPLETED**, exit code `0:0` | Both distributed and lumped final CSVs were generated; scientific and missing-value QC remains |

To check the final result on Fir:

```bash
sacct -j 9063058 --format=JobID,State,ExitCode,Elapsed,MaxRSS
cat 3c_spatial_attributes/slurm_logs/attributes_9063058_0.out
cat 3c_spatial_attributes/slurm_logs/attributes_9063058_0.err
```

### Completed MX_1023 pilot (December 7, 2026)

The second pilot, job `9063058_0`, finished on node `fc30547` from **15:15:34 to 15:18:52** with `COMPLETED` (exit code `0:0`). `seff` reported 3 min 18 s wall-clock, 2 min 6 s CPU utilized, 15.91% CPU efficiency (4 requested cores), and 8.04 GB peak memory (12.57% of 64 GB requested). These utilization figures describe only MX_1023, not the other 20 basins.

The log confirms execution of terrain, SoilGrids, Pelletier, GLHYMPS, HydroLAKES, forest height, GLCLU2019, LGRIP30, LAI, WorldClim and consolidation. It reported **193 distributed HRUs** and **1 lumped HRU**, and generated both final CSVs:

```text
outputs/domain_MX_1023/attributes/MX_1023_attributes.csv
outputs/domain_MX_1023/lumped/attributes/MX_1023_lumped_attributes.csv
```

The **initial** consolidation reported **468 rows for each configuration**, with **6,186 blank entries in distributed** and **34 blank entries in lumped**; both audits were marked `partial_missing_data`. These are the original pilot counts, **before** the Pelletier column-name correction described in Section 17. After that correction, the counts fell to **4,642** and **26** respectively. The SoilGrids processing report assessed 84 layers and flagged six `cfvo_*_uncertainty` layers as `no_valid_source_pixels` (0/193 distributed HRUs and 0/1 lumped HRUs). Do not interpret a successful job exit as proof that all input attribute data are complete. Inspect the two CSVs and audit files before broader production:

```text
3c_spatial_attributes/reports/MX_1023/distributed.json
3c_spatial_attributes/reports/MX_1023/lumped.json
```

The logs state that original DEM/source data, SUMMA files, and intermediate module CSVs were preserved. This was a successful execution test, but scientific validation of attribute values, units, missingness and expected schema remains a separate step.

## 11. Reproduction script for other Fir users

A companion script, `setup_nwam_step11_dorothy_env.sh`, is supplied. It:

- Creates a **new** virtual environment at `$HOME/virtual-envs/nwam-fir-step11` and refuses to overwrite one that already exists.
- Loads Fir's Python 3.12.4, GDAL 3.9.1, scipy-stack, python-build-bundle, and libspatialindex modules.
- Installs the locally available NumPy 1.26.4 wheel and required geospatial Python packages.
- Installs a user-supplied, prebuilt serial netCDF4 1.7.4 wheel compatible with the Fir Python and NetCDF/HDF5 libraries. The script does not build this wheel.
- Checks native netCDF library linkage, Python imports, GDAL arrays, and a basic PROJ conversion.

A user should review its module versions and source availability before running it. Run installation on a compute node, and keep the original `nwam-fir` environment unchanged. The script requires the repository's `load_nwam_step11.sh` to be updated as in Section 8 for runtime use. **The companion setup script is proposed/reconstructed from recorded steps and has not itself been executed end-to-end.**

## 12. Points to discuss with Arman

1. I found `load_nwam_step11.sh` but could not locate the Step 11-specific script that creates `$HOME/virtual-envs/nwam-fir-step11` in the checkout I inspected. Is an installer maintained elsewhere?
2. The previously working `nwam-fir` setup uses NumPy 2.4.2, which is incompatible with Fir GDAL 3.9.1's `gdal_array` extension needed by the Step 11 SoilGrids extractor. I isolated NumPy 1.26.4 in a separate Step 11 virtual environment to avoid changing Steps 1–9.
3. Fir's default netCDF4 wheel selected MPI-linked NetCDF/HDF5. The original Step 11 MPI preload worked for an interactive import test but failed in Slurm (`MPI_Init_thread` and PMI compatibility errors). Replacing this wheel with the existing serial netCDF4 build removed the MPI library requirement for the Step 11 import tests.
4. The Step 11 runner uses one Python process per array task, without explicit MPI launches in the inspected code. A serial netCDF4 build appears simpler for this step; this is a **Step 11-specific recommendation**, not a statement about other model workflows.
5. The initial environment changes affected only the setup, loader and Slurm launcher. A separate Pelletier consolidation correction was subsequently made. All 21 basins have now completed Step 11 processing and structural QA. Remaining missing-data issues are documented in Section 18.

---

*This report records the December 7, 2026 troubleshooting and testing sequence. Personal authentication data and unrelated terminal output have been excluded.*

## 13. My full editing and troubleshooting history (`nano`, `git restore`, and `sed`)

I am adding this history because the working version was **not** produced in one edit. I tried the existing Fir loader first, modified the wrapper while testing, restored it from Git, then made a smaller final change after identifying the netCDF4 problem. I do not want the unsuccessful experiments to be mistaken for recommended setup instructions.

### 13.1 Checking which installation scripts were available

I inspected the repository root, `2_install/`, and the existing shell scripts. The relevant files were:

```text
setup_nwam_fir.sh                         # General Fir environment installer
load_nwam_fir.sh                          # Existing Steps 1–9 environment loader
load_nwam_step11.sh                       # Step 11 environment loader; not an installer
3c_spatial_attributes/run_multibasin_attributes_array.sh
update_nwam_env.sh                        # Older Conda update; /work/comphyd_lab path
create_nwam_parallel_env.sh               # Older Conda setup; /work/comphyd_lab path
```

I also inspected `environment_nwam.yml` and `environment_nwam_parallel.yml`. They describe older Python 3.10 Conda environments, whereas this reproduction on Fir uses modules and Python 3.12 virtual environments. I could not find a Step 11-specific **creation** script corresponding to the path that `load_nwam_step11.sh` expects. The loader contained `source "$HOME/virtual-envs/nwam-fir-step11/bin/activate"`, but the directory did not yet exist. My first `source` produced `No such file or directory`.

I briefly tried changing the Step 11 loader's virtual-environment path to `nwam-fir`, using `nano load_nwam_step11.sh`, hoping that I could reuse the existing environment. That caused the loader's MPI detection to report `ERROR: MPI library missing`, because the old environment uses serial netCDF4. I restored the loader path rather than trying to force its MPI code to work with the wrong environment. This was an exploratory edit, not the final solution.

### 13.2 Temporary edits to the Slurm wrapper

During debugging I also opened the runner repeatedly using:

```bash
nano 3c_spatial_attributes/run_multibasin_attributes_array.sh
```

I temporarily replaced `REPO_DIR="${SLURM_SUBMIT_DIR:?}"` with the absolute repository path and used `source "$REPO_DIR/load_nwam_fir.sh"` instead of the Step 11 loader. I also temporarily removed the `LD_PRELOAD` prefix. This helped isolate environment errors but **was not the intended final wrapper**.

Running the wrapper directly from the terminal with `bash` did not work because `SLURM_ARRAY_TASK_ID` is supplied only when Slurm launches an array task. I also copied lines out of the wrapper into an interactive shell before setting `REPO_DIR`; that produced `/load_nwam_step11.sh: No such file or directory`. These are command-context errors, unrelated to the Python algorithms.

Once I understood that issue, I restored only the Slurm wrapper from the current Git commit:

```bash
cd /project/6102189/dorolin/Github/NAWM-CWARHM-MX
git diff -- 3c_spatial_attributes/run_multibasin_attributes_array.sh
git restore -- 3c_spatial_attributes/run_multibasin_attributes_array.sh
bash -n 3c_spatial_attributes/run_multibasin_attributes_array.sh
```

The restored file again used `SLURM_SUBMIT_DIR`, `load_nwam_step11.sh`, and `LD_PRELOAD="$NWAM_STEP11_MPI_LIB"`. Git restore only resets this tracked script to the current commit; it does not fix installed libraries and does not touch completed Steps 1–9 outputs. I later removed MPI preload **for the actual final serial environment**.

### 13.3 Checking that MPI was not called by the Step 11 Python workflow

Before removing the MPI dependency, I inspected the actual code rather than assuming it was not needed:

```bash
grep -R -n -E 'mpi4py|MPI\.|gdal_array|from osgeo import' \
    3b_parameters/ 3c_spatial_attributes/ --include='*.py'

grep -nE 'gdal|ReadAsArray|WriteArray' \
    3b_parameters/SOILGRIDS/2_extract_domain/extract_domain.py
```

The inspected Step 11 workflow did not explicitly call `mpi4py` or launch `mpirun`; its Slurm array runs one Python process per basin. That makes a **serial netCDF4 dependency sufficient for the observed extraction path**. It does **not** mean that mizuRoute, other NAWM workflows, or parallel numerical components never need MPI. In fact, the old environment specifications include MPI for other purposes. My problem was that the MPI-linked netCDF4 extension attempted to initialize OpenMPI inside this otherwise serial Slurm array task.

### 13.4 The first real pilot failed before processing data

Once I corrected the missing Fir allocation argument (`--account=rrg-alpie_cpu`), the first batch pilot was submitted as job `9061071_0`. The job reached a compute node but failed in 8 seconds. The `.err` file reported `MPI_Init_thread` and an OpenMPI/Slurm PMI incompatibility. This was before the terrain, soil, or other attribute modules began. I did **not** use `mpirun` in the submission command, and adding `mpirun` would not have solved a serial extraction workflow.

The difference between the successful **interactive** `LD_PRELOAD="$MPI_LIB" python -c ...` test and the failed **Slurm** task was important: an import passing interactively was not enough to validate the launcher.

### 13.5 Reusing the old serial netCDF4 wheel

I checked the original `nwam-fir` `_netCDF4` extension using `ldd`. Its dependencies pointed to the **serial** `netcdf/4.9.2` and `hdf5/1.14.2` modules, with no MPI libraries shown. I also found the already-built wheel in my scratch directory. I installed this one wheel into the new virtual environment using `--force-reinstall --no-deps`; I did **not** rebuild the environment or change the old one.

At first, imports still failed with `ModuleNotFoundError: No module named 'pandas'`. I loaded `scipy-stack/2026a` after activating the venv and accidentally obtained NumPy 2.4.2 and pandas under a Python **3.11** path, so GeoPandas could not be found. The correct sequence was to `deactivate`, `module --force purge`, load **all** modules (Python 3.12 included), and **only then** activate `nwam-fir-step11`. This restored local NumPy 1.26.4 and the Python 3.12 pandas module. The serial netCDF4 import, GDAL array test and PROJ transform then passed together.

This is why the final setup instructions emphasize module order. A `nwam-fir-step11` prompt alone is not proof that Python is resolving packages from the intended environment. Check both `python --version` and `numpy.__file__`.

### 13.6 Editing the two shell scripts for the final serial environment

I edited the loader and wrapper using:

```bash
nano load_nwam_step11.sh
nano 3c_spatial_attributes/run_multibasin_attributes_array.sh
```

In the **loader**, I removed the `MPI_LIB=$(ldd ...)` lookup, the `[[ -f "$MPI_LIB" ]]` guard, `export NWAM_STEP11_MPI_LIB`, and the `LD_PRELOAD="$MPI_LIB" python -c ...` import test. I replaced that last test with direct imports from the actual Step 11 packages. I also made the `deactivate` check safe for batch shells:

```bash
if [[ -n "${VIRTUAL_ENV:-}" ]] && declare -F deactivate >/dev/null; then
    deactivate
fi
```

In the **wrapper**, I changed only the actual execution line from `LD_PRELOAD="$NWAM_STEP11_MPI_LIB" python ...` to `python ...`. I did not remove the `--execute` flag or the WorldClim flag. The array index, task file and processing order stayed the same.

My first attempt to replace `mpi4py` with `python-build-bundle` and `libspatialindex` in the loader using a multi-expression `sed` failed with:

```text
sed: -e expression #1, char 23: unknown option to `s'
```

The environment was not damaged by that failed `sed` command. I then ran the simpler replacement:

```bash
sed -i \
  's@mpi4py/4.0.3 || return 1@python-build-bundle/2026a \\\n    libspatialindex/1.9.3 || return 1@' \
  load_nwam_step11.sh
```

I also removed temporary `# It doesn't work`, `#LD_PRELOAD=...`, and `# Replace with` lines from the Slurm wrapper. Those were development notes, not useful code comments. The final two files passed `bash -n` and the updated loader printed `STEP 11 ENVIRONMENT: PASS` with NumPy 1.26.4. I verified the changes using `git diff`, `grep` and `sed -n` before submitting the successful pilot.

The final minimal code changes are summarized in Section 8; they should be treated as the proposed PR diff. The earlier `nano` trials and failed commands should be preserved **in this troubleshooting note only**.

## 14. Setup instructions for a new Fir user

I wrote `setup_nwam_step11_dorothy_env.sh` for users who do not already have a Step 11 environment. The script is in the repository root alongside `setup_nwam_fir.sh` and `load_nwam_step11.sh`. It creates the Step 11 environment without touching `nwam-fir`. It uses `virtualenv --system-site-packages`, pins NumPy 1.26.4 from Fir's wheelhouse, and installs a **serial** netCDF4 wheel last. It deliberately refuses to overwrite an existing environment.

Before running it, a new user should have (a) a Fir account and access to the required software modules, (b) a checked-out repository, and (c) a compute-node allocation. It is also important to check access to the source datasets separately; installing the environment does not grant access to `/project/rrg-mclark` or `/project/rrg-alpie`.

From a **login node**, obtain a short interactive compute allocation with an account valid for that user, for example:

```bash
srun --account=rrg-alpie --cpus-per-task=2 --mem=8G --time=02:00:00 --pty bash
```

Inside the compute-node shell, start with no active venv:

```bash
cd /path/to/NAWM-CWARHM-MX
deactivate 2>/dev/null || true
bash setup_nwam_step11_dorothy_env.sh
```

`deactivate` is only needed if an existing venv is active. On a different Fir account, use its own valid `--account` value. The script writes the new environment under `$HOME/virtual-envs/nwam-fir-step11`; each user gets their **own** home directory. No hard-coded user home path is needed. The installer checks the NumPy/GDAL array interface, serial netCDF4 linkage and PROJ database before reporting success.

**Wheel selection matters:** My reproduction reused the serial netCDF4 wheel at `/scratch/dor233/nwam-netcdf4-build/wheels/`. Other users must obtain a compatible serial netCDF4 wheel before running `setup_nwam_step11_dorothy_env.sh` and supply its path as the first argument. The installer checks the library linkage and refuses to overwrite an existing environment. Its fresh installation was successfully tested on Fir using a prebuilt serial netCDF4 wheel.

A user with an **already working** serial Step 11 environment should **not** rerun the setup script. Instead:

```bash
cd /path/to/NAWM-CWARHM-MX
source load_nwam_step11.sh
python -c 'import numpy, netCDF4; from osgeo import gdal_array; print(numpy.__version__, netCDF4.__version__)'
```

The repository's runtime loader must be the updated **serial** version (Section 8), not the original MPI-preload loader. The setup script does not silently rewrite an existing Git-tracked loader or the Slurm wrapper.

## 15. Pilot rerun, verification, and scientific QC

Do not rerun completed Steps 1–9 and do not resubmit an already completed MX_1023 pilot just to check it. Job `9063058_0` has already completed and the output CSVs exist. For a new basin, first check `attribute_resume_existing` and the available output files. The setup task is separate from output processing.

For a fresh pilot on Fir, submit from the repository **root** because the wrapper uses `SLURM_SUBMIT_DIR`:

```bash
cd /path/to/NAWM-CWARHM-MX
CWARHM_ROOT="$(pwd -P)"
STEP11_PILOT="$CWARHM_ROOT/3c_spatial_attributes/reports/MX_step11/MX_step11_pilot.txt"
mkdir -p 3c_spatial_attributes/slurm_logs
cat "$STEP11_PILOT"

sbatch --account=rrg-alpie_cpu --array=0 \
    --output="$CWARHM_ROOT/3c_spatial_attributes/slurm_logs/attributes_%A_%a.out" \
    --error="$CWARHM_ROOT/3c_spatial_attributes/slurm_logs/attributes_%A_%a.err" \
    3c_spatial_attributes/run_multibasin_attributes_array.sh "$STEP11_PILOT"
```

Replace the account with the appropriate allocation for that user. The pilot file must contain exactly the intended control file. Do not regenerate Step 11 controls after making manual source-path fixes unless those edits are reapplied. The default 4 CPUs, 64 GB and 12 h are the original wrapper's requests, not measured requirements for every basin.

The job exit alone is insufficient for scientific QC. For MX_1023 I would review at least:

```bash
cd /project/6102189/dorolin/Github/NAWM-CWARHM-MX
sacct -j 9063058 --format=JobID,State,ExitCode,Elapsed,MaxRSS
seff 9063058_0

tail -30 3c_spatial_attributes/slurm_logs/attributes_9063058_0.out
cat 3c_spatial_attributes/reports/MX_1023/distributed.json
cat 3c_spatial_attributes/reports/MX_1023/lumped.json

head -5 outputs/domain_MX_1023/attributes/MX_1023_attributes.csv
head -5 outputs/domain_MX_1023/lumped/attributes/MX_1023_lumped_attributes.csv
```

The original pilot log recorded 468 output **attribute rows** in each consolidated file; this is **not 468 HRUs**. It reported 193 distributed HRUs and 1 lumped HRU. The initial 6,186 distributed and 34 lumped missing entries were reduced to 4,642 and 26 after the consolidation correction in Section 17. SoilGrids alone reported six CFVO uncertainty layers with no valid source pixels. These omissions need to be evaluated against the available source coverage and the intended CAMELS-SPAT schema. I would not fill the blanks automatically or silently treat them as zeros. The terrain log states that the original DEM is unchanged; the extraction logs also state that existing SUMMA files were unchanged.

For scaling, the observed MX_1023 pilot used only 8.04 GB memory with 64 GB requested, and its CPU efficiency was 15.91%. That suggests potential resource savings, but I would profile at least one larger basin before reducing memory or running a high-concurrency 20-basin array. Dataset size, HRU count and shared filesystem I/O can vary among basins. Keep concurrency low while validating results.

## 16. Notes for Arman / PR review

The main item I would like Arman to review is the missing installation step: `load_nwam_step11.sh` expects a dedicated venv but I could not find an accompanying setup script in the checkout I examined. I initially reused `nwam-fir` because Steps 1–9 worked with it, but its NumPy 2.4.2 was incompatible with the Fir GDAL array extension needed by the Step 11 SoilGrids code. Building a separate venv with NumPy 1.26.4 solved that part.

The second environment issue was how `netCDF4` was installed. Fir's default wheel selected MPI-linked libraries, and the original `LD_PRELOAD` workaround passed an interactive import but failed when launched by Slurm. I reused the **serial** netCDF4 wheel already produced for the original Fir environment, and removed MPI preload from the Step 11 loader and Slurm wrapper. This was sufficient for one end-to-end MX_1023 pilot, including the distributed and lumped output CSVs. I do not propose changing the numerical or spatial attribute extraction algorithms based on this finding. Separately, post-run QC identified a small consolidation-only Pelletier column-name correction (Section 17); it does not change raster extraction or the final attribute schema.

For the PR I would submit the Step 11 environment loader, Slurm launcher, Pelletier consolidation correction, reproduction documentation, and the standalone setup script for review. The loader, launcher, and consolidation changes were validated across 21 CAMELS-MX basins. The setup script was successfully tested using a new virtual environment and a prebuilt serial netCDF4 wheel. Full basin extraction was not repeated in the test environment. Generated CSVs, temporary rasters, virtual environments, and cached wheels should remain outside Git.

### Final file placement

```text
NAWM-CWARHM-MX/
├── setup_nwam_step11_dorothy_env.sh                          # New proposed installer
├── load_nwam_step11.sh                               # Updated for serial netCDF4
├── 3c_spatial_attributes/
│   └── run_multibasin_attributes_array.sh            # Removed MPI preload only
└── docs/
    └── CAMELS_MX_Step11_FIR_Reproduction_Dorothy.md
```

This note documents the Step 11 reproduction completed on Alliance Fir during 7–8 December 2026. All 21 basins completed processing and structural QA. The standalone installer and remaining scientific data-quality issues require further review.


## 17. Post-run QC: Pelletier attribute names did not match the consolidation schema

I found this after the serial-environment pilot had already completed successfully. This was a **separate data-consolidation issue**, not another GDAL, NumPy or MPI failure. I am recording it here because `COMPLETED (exit 0)` did not mean that every scientific attribute was populated. I also wanted to keep the original output names and avoid running the raster modules again.

### 17.1 First QA results and the missing-value pattern

After job `9063058_0` finished for `MX_1023`, the initial consolidation logged:

```text
distributed: 193 HRUs; 468 rows; 6186 blanks; partial_missing_data
lumped: 1 HRUs; 468 rows; 34 blanks; partial_missing_data
```

I ran the existing validator rather than relying on the Slurm exit status:

```bash
cd /project/6102189/dorolin/Github/NAWM-CWARHM-MX
python 3c_spatial_attributes/validate_attributes.py \
    --task-file 3c_spatial_attributes/reports/MX_step11/MX_step11_pilot.txt \
    --expected-rows 468 \
    --report-dir 3c_spatial_attributes/reports/MX_step11/qa_pilot
```

The validator reported one control, zero QA issues and **6,220 missing numeric cells**. The file `qa_pilot/missing_by_attribute.csv` showed that these were concentrated in three groups, rather than spread across all attributes:

| Missing group | Distributed | Lumped | Total |
|---|---:|---:|---:|
| SoilGrids `cfvo_*_uncertainty_{min,mean,max,std}`, six depths | 4,632 | 24 | 4,656 |
| Pelletier `sedimentary_thickness_*` and `average_thickness_*` | 1,544 | 8 | 1,552 |
| HydroLAKES `open_water_area_std` and `open_water_volume_std` | 10 | 2 | 12 |
| **Total** | **6,186** | **34** | **6,220** |

`QA issues: 0` was not the same as zero missing values: the QA-issue file contained only its CSV header, while the missing-value report listed the scientific blanks.

### 17.2 Checking Pelletier intermediate outputs before changing code

The Pelletier processing log said that `soil_thickness`, `regolith_thickness`, `sedimentary_deposit_thickness`, and `average_soil_and_sedimentary_deposit_thickness` were all created. I checked the actual intermediate CSV and the central metadata instead of rerunning the extraction:

```bash
head -3 outputs/domain_MX_1023/attributes/pelletier/hru_pelletier_attributes.csv
grep -niE 'average_thickness|sedimentary_thickness|average_soil|sedimentary_deposit' \
    3c_spatial_attributes/attribute_metadata.csv

python - <<'PY'
import pandas as pd
f = 'outputs/domain_MX_1023/attributes/pelletier/hru_pelletier_attributes.csv'
df = pd.read_csv(f)
print(df.shape)
print(df.filter(regex='thickness').isna().sum().to_string())
PY
```

The distributed Pelletier file was **193 rows × 23 columns**, and none of its thickness columns contained NaN. However, the names were different:

| Central schema (`attribute_metadata.csv`) | Actual Pelletier intermediate CSV |
|---|---|
| `sedimentary_thickness_min/mean/max/std` | `sedimentary_deposit_thickness_min/mean/max/std` |
| `average_thickness_min/mean/max/std` | `average_soil_and_sedimentary_deposit_thickness_min/mean/max/std` |

The values existed; the consolidation lookup was using names that were not present in the intermediate file. The lumped output showed the same eight blank schema attributes.

### 17.3 Confirming where consolidation lost the values

I inspected `3c_spatial_attributes/consolidate_nwam_attributes.py`, especially `build_rows()`. It first reads each module CSV using its real column names:

```python
for col in columns:
    values[module, col] = pd.to_numeric(df[col], errors='coerce').replace([np.inf, -np.inf], np.nan)
```

When the schema is supplied, the output catalog instead uses the metadata `attribute` names:

```python
catalog = [(x['module'], x['attribute'], x['category'], x['source'], x['unit'])
           for x in schema if x['module'] in modules]
```

The original lookup was:

```python
v = values.get((module, col))
```

For the two Pelletier groups above, the key was absent, so `v` became `None`. The script then wrote a blank for every HRU. This explains the exact pattern in `missing_by_attribute.csv`.

### 17.4 Minimal correction: map source columns, keep final names unchanged

I did **not** rename the central schema or change the Pelletier extraction calculations. `attribute_metadata.csv` defines the final 468-row attribute catalog; changing it would also rename the published CSV attributes. Instead, I changed only the source-column lookup in `build_rows()`:

```python
for module, col, category, source, unit in catalog:
    row = {'Category': category, 'Attribute': col, 'Unit': unit, 'Source': source}
    source_col = col
    if module == 'pelletier':
        source_col = source_col.replace('sedimentary_thickness_', 'sedimentary_deposit_thickness_').replace('average_thickness_', 'average_soil_and_sedimentary_deposit_thickness_')
    v = values.get((module, source_col))
    if v is None: unavailable.append(f'{module}:{col}')
```

Only the **source-column lookup** changes. The `Attribute` value written to the final CSV still comes from `col`, so the original final schema, its row ordering, and the scientific values from the intermediate Pelletier file are preserved. This is a narrow compatibility fix between two existing naming conventions.

Before committing, I should check the edited script with `python -m py_compile` and review `git diff`. The successful MX_1023 consolidation and QA runs already verify the behavior of the edit. In the PR this should be described as a **Pelletier metadata/intermediate-column mismatch fix**, not a change to the spatial extraction algorithm.

### 17.5 Reusing the completed outputs: consolidation only

The intermediate module CSVs already existed, so I did not rerun terrain, SoilGrids, Pelletier, LAI, WorldClim or the complete Slurm array. I ran only:

```bash
cd /project/6102189/dorolin/Github/NAWM-CWARHM-MX
source load_nwam_step11.sh

python 3c_spatial_attributes/consolidate_nwam_attributes.py \
    3c_spatial_attributes/reports/MX_step11/controls/control_MX_1023.txt \
    --mode both \
    --schema 3c_spatial_attributes/attribute_metadata.csv \
    --with-worldclim
```

This rewrote the **two MX_1023 final attribute CSVs and their audit JSONs**, using the existing intermediate CSVs. The output was exactly as expected:

```text
STEP 11 ENVIRONMENT: PASS
distributed: 193 HRUs; 468 rows; 4642 blanks; partial_missing_data
lumped: 1 HRUs; 468 rows; 26 blanks; partial_missing_data
All parameters/ datasets and intermediate module CSVs preserved.
```

I then reran the same QA command and obtained:

```text
Controls: 1
QA issues: 0
Missing numeric cells: 4668
```

The Pelletier missing attributes disappeared from `missing_by_attribute.csv`. The counts changed by exactly **1,552 cells**: distributed **6,186 → 4,642** (1,544 recovered) and lumped **34 → 26** (8 recovered). This is direct confirmation that the column-name lookup was responsible. The number and names of final schema rows stayed unchanged.

### 17.6 What is still missing, and why I did not fill it automatically

The remaining **4,668** empty cells have a different origin:

- **SoilGrids:** Six `cfvo` uncertainty depths × four statistics × 194 HRUs (193 distributed + one lumped) = **4,656 blanks**. The original SoilGrids report explicitly marked every one of these depths `no_valid_source_pixels`. The exact cause in the source rasters (coverage, NoData values, or raster handling) still needs investigation; I did not treat these as zeros.
- **HydroLAKES:** `open_water_area_std` and `open_water_volume_std` account for **12 blanks** (five distributed HRUs for each, and one lumped HRU for each). The extraction log reported only one lake intersecting MX_1023. The missing standard deviations may reflect sample counts or the implemented statistical definition, but that has **not yet been confirmed** from the HydroLAKES script and intermediate values.

The final files remain `partial_missing_data` for these reasons, even though both the Step 11 job and the post-fix QA structural checks passed. I would not change scientific missing-value behavior just to obtain a zero missing count.

### 17.7 Follow-up for the other basins and PR

The original 21-basin Slurm array (`9067992`) completed successfully. After correcting the Pelletier column-name mismatch, I reused the existing intermediate CSVs and reran consolidation for the remaining 20 basins. Final QA reported zero structural issues and 715,792 missing numeric cells across all 21 basins. The complete results are documented in Section 18.

For Arman's review, the Step 11 changes now fall into two separate issues: (1) the dedicated serial environment and removal of the unnecessary MPI preload for this runner, and (2) this small Pelletier source-column lookup correction. Both were identified during actual Fir reproduction. The final schema is unchanged, and neither fix requires rerunning Steps 1–9.


## 18. Final 21-basin completion and issues I came across

### 18.1 Final Step 11 execution

The Step 11 Slurm array (`9067992`) completed successfully for all 21 CAMELS-MX basins, with exit code `0:0` for every task. Both distributed and lumped attribute outputs were generated, with 468 attribute rows per configuration.

During post-run QA, I identified a mismatch between the Pelletier intermediate CSV column names and `attribute_metadata.csv`. I corrected the source-column lookup in `3c_spatial_attributes/consolidate_nwam_attributes.py`, as described in Section 17.

I first tested the correction on MX_1023, then reran only the consolidation step for the remaining 20 basins. I reused the existing intermediate CSV files and did not rerun the spatial extraction modules or the full Slurm array.

Final QA results:

| Metric | Before correction | After correction |
|---|---:|---:|
| Basins | 21 | 21 |
| QA issues | 0 | 0 |
| Missing numeric cells | 759,704 | 715,792 |
| Recovered Pelletier values | — | 43,912 |

The Pelletier missing attributes disappeared from the final `missing_by_attribute.csv`. This confirms that the column-name correction worked across all 21 basins.

### 18.2 Remaining missing attributes

The final QA reported 715,792 missing numeric cells:

| Source | Missing cells |
|---|---:|
| SoilGrids CFVO uncertainty | 677,520 |
| Other Soil attributes | 31,706 |
| Open water | 4,750 |
| Land cover (LAI) | 1,800 |
| Topography (aspect) | 16 |
| **Total** | **715,792** |

These missing values are separate from the Pelletier column-name issue. They were not replaced with zeros.

### 18.3 Investigation of SoilGrids CFVO uncertainty

I checked the SoilGrids processing reports for all 21 basins. All six CFVO uncertainty layers were consistently reported as `no_valid_source_pixels`.

The source TIFF files are present under `/project/6079554/datasets/NorthAmerica_geospatial/soilgrids/raw/cfvo/`.

I compared the source raster values within the MX_1023 catchment bounding box using Rasterio. The six CFVO uncertainty depths produced the following results:

| Depth | Valid pixels |
|---|---:|
| 0–5 cm | 0 / 50,414 |
| 5–15 cm | 0 / 50,414 |
| 15–30 cm | 0 / 50,414 |
| 30–60 cm | 0 / 50,414 |
| 60–100 cm | 0 / 50,414 |
| 100–200 cm | 0 / 50,414 |

For comparison, `cfvo_0-5cm_mean.tif` contained 50,389 valid pixels out of 50,414 in the same MX_1023 bounding-box area.

The CFVO uncertainty TIFFs therefore contain no valid pixels in the tested MX_1023 area. This agrees with the Step 11 extraction reports. The available evidence points to an input raster data-availability problem rather than a consolidation error.

However, I have not determined whether this issue originated in the original SoilGrids product or in the subsequent downloading and preparation of these TIFF files.

### 18.4 Completion status and issues to report

Step 11 processing and structural QA are complete for all 21 CAMELS-MX basins on Alliance Fir. The environment compatibility problems and the Pelletier attribute-name mismatch have been resolved.

The following items remain open for scientific QA and upstream review:

1. Investigate the preparation and validity of the six SoilGrids CFVO uncertainty TIFFs.
2. Review the remaining SoilGrids missing attributes.
3. Check missing standard deviations from HydroLAKES and the missing LAI and terrain aspect values.
4. Review the Step 11 environment and consolidation changes before merging the PR.

No further full Step 11 rerun is needed based on the current findings. Missing values are retained pending verification of the input datasets and statistical definitions.

## 19. Step 11 environment setup and independent reproduction

### 19.1 Why I changed the original environment

The existing `nwam-fir` environment was used for earlier preprocessing steps, but its NumPy 2.4.2 was incompatible with the GDAL 3.9.1 Python array bindings on Fir.

The original Step 11 loader also used MPI preload for an MPI-linked netCDF4 installation. This caused `MPI_Init_thread` errors in Slurm.

I created a separate `nwam-fir-step11` virtual environment using NumPy 1.26.4 and serial netCDF4 1.7.4. The original environment and spatial extraction algorithms were not modified.

### 19.2 Install Step 11 for a new Fir user

Requirements:

- Access to Alliance Fir and the NAWM-CWARHM-MX repository.
- A compute-node allocation.
- A compatible prebuilt serial netCDF4 1.7.4 wheel for Python 3.12.
- Access to the required geospatial input datasets.

On a Fir login node, request an interactive compute node:

```bash
srun --account=YOUR_ACCOUNT --cpus-per-task=2 --mem=8G --time=02:00:00 --pty bash
```

On the compute node:

```bash
cd /path/to/NAWM-CWARHM-MX
deactivate 2>/dev/null || true
bash setup_nwam_step11_dorothy_env.sh /path/to/serial-netcdf4.whl
```

The script creates `$HOME/virtual-envs/nwam-fir-step11`. It does not overwrite an existing environment and does not build the serial netCDF4 wheel.

### 19.3 Load the environment

After installation:

```bash
cd /path/to/NAWM-CWARHM-MX
source load_nwam_step11.sh
```

Expected output:

```text
STEP 11 ENVIRONMENT: PASS
```

Check the interpreter and installed packages:

```bash
which python
python --version
python -c 'import numpy, geopandas, rasterio, netCDF4; print(numpy.__version__, geopandas.__version__, rasterio.__version__, netCDF4.__version__)'
python 3c_spatial_attributes/run_multibasin_attributes.py --help
```

The installation script runs in a child Bash process, so the user must load the environment separately after installation. The Step 11 Slurm launcher loads the environment automatically.

### 19.4 Independent setup verification (8 December 2026)

I independently tested the setup script by creating a new virtual environment at `$HOME/virtual-envs/nwam-fir-step11-test`.

```bash
export NWAM_STEP11_VENV="$HOME/virtual-envs/nwam-fir-step11-test"
bash setup_nwam_step11_dorothy_env.sh /path/to/serial-netcdf4.whl
```

The installation completed with `STEP 11 ENVIRONMENT: PASS`.

I copied the production loader to a local `load_nwam_step11_test.sh`, changing only the virtual environment path. The test loader also returned `STEP 11 ENVIRONMENT: PASS`.

Verified versions: Python 3.12.4, NumPy 1.26.4, pandas 3.0.0, GeoPandas 1.1.4, Rasterio 1.4.3, Rasterstats 0.19.0, netCDF4 1.7.4, and xarray 2026.9.0.

GDAL `ReadAsArray()`, PROJ coordinate transformation, Python package imports, and the Step 11 command-line entry point all passed.

This verifies fresh environment installation, loading, and program startup using a prebuilt serial netCDF4 wheel. A complete basin extraction was not rerun using the new test environment.

### 19.5 Files changed for the GitHub PR

- `setup_nwam_step11_dorothy_env.sh`: added a dedicated Step 11 environment installer.
- `load_nwam_step11.sh`: updated Fir modules and removed MPI preload requirements.
- `3c_spatial_attributes/run_multibasin_attributes_array.sh`: removed MPI preload from the Slurm runner.
- `3c_spatial_attributes/consolidate_nwam_attributes.py`: corrected Pelletier source-column mapping without changing the output schema.

The production environment completed Step 11 for all 21 CAMELS-MX basins. Final structural QA reported zero issues, with 715,792 missing numeric cells remaining for scientific review (Section 18).

The separate test loader is only a local verification file and is not required for the PR.
