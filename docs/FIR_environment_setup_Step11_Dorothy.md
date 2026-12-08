# CAMELS-MX Step 11 environment setup on Alliance Fir

**Dorothy Lin — reproduction notes, December 2026**
**Repository:** `NAWM-CWARHM-MX`
**Workflow:** `3c_spatial_attributes` (Step 11; distributed and lumped attributes)

This guide documents how I set up and independently tested the Step 11 Python environment on Alliance Fir. It is intended for users who are new to the Fir workflow. The commands reflect the configuration I tested in December 2026; module and wheel availability may change. For the longer troubleshooting history, Pelletier consolidation correction, 21-basin execution, and scientific QA, see [CAMELS_MX_Step11_FIR_Reproduction_Dorothy.md](CAMELS_MX_Step11_FIR_Reproduction_Dorothy.md).

## 1. Why Step 11 needs its own environment

I had already processed the earlier CAMELS-MX steps using the existing `nwam-fir` Python environment. I did **not** want to change that working environment just to run Step 11.

Two problems occurred when I began Step 11:

1. **NumPy and GDAL incompatibility.** The existing `nwam-fir` environment resolved NumPy 2.4.2, while Fir's GDAL 3.9.1 Python array extension was built against NumPy 1.x. Simple GDAL imports could pass, but `from osgeo import gdal_array` and raster `ReadAsArray()` failed. Step 11 uses these GDAL array operations in its SoilGrids processing.
2. **MPI-linked netCDF4 in a serial Step 11 job.** The initially installed Fir `netCDF4` wheel linked against MPI-enabled NetCDF/HDF5. The old Step 11 loader used `LD_PRELOAD` to work around import errors. Although a Python import test passed interactively, a Slurm pilot failed with `MPI_Init_thread` / OpenMPI-PMI errors. The Step 11 array runs one Python process per basin and did not need that MPI-linked Python dependency for the processing path I checked.

I therefore created a **separate** virtual environment, `nwam-fir-step11`, with NumPy 1.26.4 and **serial** netCDF4 1.7.4. The original `nwam-fir` environment and the spatial extraction algorithms were left unchanged.

The relevant repository files are:

| File | Purpose |
|---|---|
| `setup_nwam_step11_dorothy_env.sh` | Creates a new Step 11 virtual environment and checks its dependencies |
| `load_nwam_step11.sh` | Loads the Fir modules and the normal Step 11 environment |
| `3c_spatial_attributes/run_multibasin_attributes_array.sh` | Runs Step 11 from a Slurm array, using the loader |
| `3c_spatial_attributes/consolidate_nwam_attributes.py` | Contains the separately verified Pelletier source-column mapping correction |

## 2. Requirements before installation

You need:

- An Alliance Fir account and an allocation that allows compute-node jobs.
- A local checkout of the `NAWM-CWARHM-MX` repository containing the scripts listed above.
- Access to Fir's `StdEnv/2023`, Python 3.12.4, `scipy-stack/2026a`, GDAL 3.9.1, `python-build-bundle/2026a`, and `libspatialindex/1.9.3` modules and their wheelhouse.
- A **prebuilt serial netCDF4 1.7.4 wheel for Python 3.12**, compatible with Fir's serial NetCDF/HDF5 libraries.
- Access to the geospatial input data for an actual Step 11 run. Installing Python packages does not provide permission to the project datasets.

**Important limitation:** `setup_nwam_step11_dorothy_env.sh` **does not build or download** the serial netCDF4 wheel. Its first argument must be the path to that wheel. The ordinary netCDF4 wheel selected from Fir's wheelhouse was MPI-linked in my tests and was not a suitable replacement.

For my reproduction, I reused the serial wheel that had previously been built for the earlier Fir environment:

```text
/scratch/dor233/nwam-netcdf4-build/wheels/netcdf4-1.7.4-cp312-cp312-linux_x86_64.whl
```

**That path is my personal scratch directory, not a shared installation path.** Other users need their own compatible serial wheel. The earlier repository script `setup_nwam_fir.sh` contains the approach I previously used for serial netCDF4, but do not execute that entire script just to obtain a wheel without first reviewing its effects on existing environments. The commands for building a new wheel are not part of this independently tested Step 11 installer.

## 3. Get a compute-node allocation

Perform package installation on a Fir **compute node**, not a login node. From a login node, request an interactive allocation, using an account available to you:

```bash
srun --account=YOUR_ACCOUNT --cpus-per-task=2 --mem=8G --time=02:00:00 --pty bash
```

The account name above is a placeholder. Use the correct allocation on your Fir account. The CPU, memory, and time settings are examples for environment setup, not requirements for a production Step 11 job.

Move to your repository checkout:

```bash
cd /path/to/NAWM-CWARHM-MX
```

Confirm that the installer, loader, and your wheel exist:

```bash
ls -l setup_nwam_step11_dorothy_env.sh load_nwam_step11.sh
WHEEL=/path/to/serial-netcdf4-1.7.4-cp312-cp312-linux_x86_64.whl
ls -lh "$WHEEL"
```

## 4. Install the normal Step 11 environment (once per user)

First leave any activated Python virtual environment:

```bash
deactivate 2>/dev/null || true
unset NWAM_STEP11_VENV
```

**Do not delete or overwrite a working environment.** The installer deliberately stops if the destination already exists. Its default destination is `$HOME/virtual-envs/nwam-fir-step11`.

Check that it does not already exist:

```bash
ls -ld "$HOME/virtual-envs/nwam-fir-step11" 2>/dev/null || true
```

If it does not exist, run:

```bash
bash setup_nwam_step11_dorothy_env.sh "$WHEEL"
```

The installer carries out these steps:

1. Loads the required Fir software modules before activating a Python environment.
2. Creates a Python 3.12 virtual environment with `--system-site-packages`, allowing it to use compatible packages from Fir's modules.
3. Installs NumPy 1.26.4 locally in that virtual environment, rather than changing NumPy in the earlier `nwam-fir` environment.
4. Installs GeoPandas 1.1.4, Rasterio 1.4.3, Rasterstats 0.19.0, xarray 2026.9.0, cftime 1.6.5, and their required dependencies using Fir's wheelhouse.
5. Installs the **supplied serial** netCDF4 1.7.4 wheel.
6. Checks that the netCDF4 extension is not linked to MPI libraries, sets `PROJ_DATA`, tests package imports, runs a GDAL `ReadAsArray()` operation, and checks a PROJ coordinate transformation.

A successful installation ends with output similar to:

```text
STEP 11 ENVIRONMENT: PASS
Python: /home/USER/virtual-envs/nwam-fir-step11/bin/python
NumPy: 1.26.4 netCDF4: 1.7.4
Installed: /home/USER/virtual-envs/nwam-fir-step11
```

**After the installer finishes, the calling terminal is not yet in the new environment.** Running `bash setup_nwam_step11_dorothy_env.sh ...` starts a child Bash process; activation inside that process does not persist in your current shell. This caused an initially confusing `ModuleNotFoundError: No module named 'geopandas'` when I tried to use the system Python immediately after installation. It was not an installation failure.

## 5. Load Step 11 for normal use

Once the environment exists, you **do not** need to run the installer again. On a new compute-node session, go to the repository and source the loader:

```bash
cd /path/to/NAWM-CWARHM-MX
source load_nwam_step11.sh
```

Expected output:

```text
STEP 11 ENVIRONMENT: PASS
```

The production loader activates:

```text
$HOME/virtual-envs/nwam-fir-step11
```

This is separate from the earlier `nwam-fir` environment. Confirm the interpreter and packages:

```bash
echo "$VIRTUAL_ENV"
which python
python --version
python -c 'import numpy, geopandas, rasterio, netCDF4; print(numpy.__version__, geopandas.__version__, rasterio.__version__, netCDF4.__version__)'
```

For the environment I tested, the versions were Python 3.12.4, NumPy 1.26.4, GeoPandas 1.1.4, Rasterio 1.4.3, and netCDF4 1.7.4. Also check the Step 11 entry point without executing a basin:

```bash
python 3c_spatial_attributes/run_multibasin_attributes.py --help
```

A working entry point displays the `--task-file`, `--index`, `--execute`, `--with-worldclim`, and `--force` options. **Do not pass `--execute` with a production control file merely to test the environment**, because that may write or replace existing results.

The production Slurm array script sources `load_nwam_step11.sh` itself, so individual jobs do not reinstall the environment.

## 6. Independently reproduce the setup without touching the working environment

I also tested the installer from scratch using a **different virtual environment name**, leaving `$HOME/virtual-envs/nwam-fir-step11` untouched. This is a useful check before a pull request.

On an allocated compute node, from the repository root:

```bash
deactivate 2>/dev/null || true
export NWAM_STEP11_VENV="$HOME/virtual-envs/nwam-fir-step11-test"
WHEEL=/path/to/serial-netcdf4-1.7.4-cp312-cp312-linux_x86_64.whl
bash setup_nwam_step11_dorothy_env.sh "$WHEEL"
```

The new installation should report:

```text
STEP 11 ENVIRONMENT: PASS
Python: /home/USER/virtual-envs/nwam-fir-step11-test/bin/python
NumPy: 1.26.4 netCDF4: 1.7.4
Installed: /home/USER/virtual-envs/nwam-fir-step11-test
```

For an immediate interactive check, load the test environment directly:

```bash
source "$HOME/virtual-envs/nwam-fir-step11-test/bin/activate"
echo "$VIRTUAL_ENV"
which python
python 3c_spatial_attributes/run_multibasin_attributes.py --help
```

To verify the **same loader logic** without editing the production loader, I copied the normal loader and changed only its activation path:

```bash
cp load_nwam_step11.sh load_nwam_step11_test.sh
sed -i 's|virtual-envs/nwam-fir-step11/bin/activate|virtual-envs/nwam-fir-step11-test/bin/activate|' load_nwam_step11_test.sh

diff -u load_nwam_step11.sh load_nwam_step11_test.sh
bash -n load_nwam_step11_test.sh

deactivate 2>/dev/null || true
module --force purge
source load_nwam_step11_test.sh
which python
python 3c_spatial_attributes/run_multibasin_attributes.py --help
```

The `diff` should show **only the virtual environment path** changed. The test loader is a local verification file; it does not need to be included in the production pull request. Do not edit the established production loader merely to switch environments for testing.

### Results from my test (8 December 2026)

| Check | Observed result |
|---|---|
| New `nwam-fir-step11-test` virtual environment created | PASS |
| Installation script import and linkage checks | PASS |
| Python 3.12.4 and local NumPy 1.26.4 | PASS |
| pandas 3.0.0, GeoPandas 1.1.4, Rasterio 1.4.3, Rasterstats 0.19.0 | PASS |
| netCDF4 1.7.4 and xarray 2026.9.0 | PASS |
| GDAL `ReadAsArray()` | PASS |
| PROJ coordinate transformation | PASS |
| Separate test loader | PASS (`STEP 11 ENVIRONMENT: PASS`) |
| `run_multibasin_attributes.py --help` | PASS |
| Complete basin extraction using the test environment | **Not run** |

The full Step 11 workflow had already completed for **21 CAMELS-MX basins** using the normal production environment. This separate test verifies **fresh environment installation, loading, and program startup**, not a second complete geospatial extraction. It also reused an already-built serial netCDF4 wheel; it did not independently reproduce that wheel's compilation.

During package installation, pip reported dependency warnings involving `poetry`/`virtualenv` and `findpython`/`platformdirs` inherited through the module environment. Those warnings did not prevent the tested Step 11 imports and checks. They should not be mistaken for proof that every unrelated package in the full module environment is conflict-free.

## 7. What I changed relative to the original Step 11 setup

| Location | Original issue | Change made |
|---|---|---|
| Step 11 installation | Loader expected a dedicated virtual environment, but I did not find its creation script in the checkout I examined | Added `setup_nwam_step11_dorothy_env.sh` to create and verify the separate environment using a supplied serial wheel |
| Python dependencies | NumPy 2.4.2 conflicted with Fir GDAL's Python array extension | Pinned NumPy 1.26.4 in `nwam-fir-step11`; did not change `nwam-fir` |
| `load_nwam_step11.sh` | MPI-linked netCDF4 import workaround using MPI detection and `LD_PRELOAD` | Loaded the required Fir Python/geospatial modules, activated the dedicated environment, checked imports without MPI preload, and set PROJ data |
| `3c_spatial_attributes/run_multibasin_attributes_array.sh` | `LD_PRELOAD="$NWAM_STEP11_MPI_LIB" python ...` caused the serial Step 11 job to depend on an MPI preload workaround | Ran the same Python command and arguments without MPI preload |
| `3c_spatial_attributes/consolidate_nwam_attributes.py` | Pelletier intermediate thickness columns had different names from the final metadata schema | Mapped only the Pelletier **source-column lookup**; kept the final attribute schema and spatial extraction calculations unchanged |

The Pelletier change is separate from the environment setup. It recovered existing attributes by reusing the completed intermediate CSVs, rather than rerunning the extraction modules. Details and the remaining missing-value analysis are in the [Step 11 reproduction report](CAMELS_MX_Step11_FIR_Reproduction_Dorothy.md).

## 8. Checks before using the setup on another Fir account

- Verify that your selected account, software modules, wheelhouse, and serial netCDF4 wheel are available on the node.
- Confirm that the target environment directory does **not** exist before installation. Never delete a working `nwam-fir` or `nwam-fir-step11` environment just to retest setup.
- Run installation on a compute node, with modules loaded by the script; then explicitly source the loader in the shell used for verification.
- Confirm that `which python` points to the intended virtual environment; a command prompt label alone is not enough.
- Check `STEP 11 ENVIRONMENT: PASS`, NumPy 1.26.4, serial netCDF4, GDAL array operations, and the Step 11 entry point.
- Do not submit a full 21-basin array merely to test Python installation. If an end-to-end test is required later, use a separate output directory and a carefully reviewed test control file to protect existing outputs.
- For scientific use, review the input dataset coverage and QA reports independently. A successful environment or Slurm exit does not imply that all attributes are populated.

**Reproduction status:** Independent installation and loading of the Step 11 environment passed on Fir on 8 December 2026 using a compatible prebuilt serial netCDF4 wheel. The normal environment was used to complete Step 11 processing for 21 basins; unresolved scientific missing values are documented separately.
