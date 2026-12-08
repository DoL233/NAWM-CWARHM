#!/usr/bin/env bash
# Recreate the verified CAMELS-MX Step 11 environment on Alliance Fir.
# Run on a compute node: bash setup_nwam_step11_dorothy_env.sh /path/to/serial-netcdf4.whl
set -euo pipefail

WHEEL="${1:?Usage: bash setup_nwam_step11_dorothy_env.sh /path/to/serial-netcdf4.whl}"
VENV="${NWAM_STEP11_VENV:-$HOME/virtual-envs/nwam-fir-step11}"
NUMPY_WHEEL="/cvmfs/soft.computecanada.ca/custom/python/wheelhouse/gentoo2023/generic/numpy-1.26.4+computecanada-cp312-cp312-linux_x86_64.whl"

case "$(hostname -s)" in login*) echo 'ERROR: Run on a Fir compute node.' >&2; exit 1 ;; esac
[[ -f "$WHEEL" && -f "$NUMPY_WHEEL" ]] || { echo 'ERROR: Required wheel not found.' >&2; exit 1; }
[[ ! -e "$VENV" ]] || { echo "ERROR: Environment already exists: $VENV" >&2; exit 1; }
[[ -z "${VIRTUAL_ENV:-}" ]] || { echo 'ERROR: Deactivate the active virtualenv first.' >&2; exit 1; }

module --force purge
module load StdEnv/2023 python/3.12.4 python-build-bundle/2026a \
    scipy-stack/2026a gdal/3.9.1 libspatialindex/1.9.3

mkdir -p "$(dirname "$VENV")"
virtualenv --no-download --system-site-packages "$VENV"
source "$VENV/bin/activate"

# NumPy 1.26 is required for Fir's GDAL 3.9.1 Python array bindings.
python -m pip install --no-index --no-deps "$NUMPY_WHEEL"
python -m pip install --no-index 'numpy<2' \
    'geopandas==1.1.4' 'rasterio==1.4.3' 'rasterstats==0.19.0' \
    'xarray==2026.9.0' 'cftime==1.6.5'

# The regular Fir netCDF4 wheel was MPI-linked; use the tested serial wheel.
python -m pip install --no-index --no-deps "$WHEEL"

export PROJ_DATA="/cvmfs/soft.computecanada.ca/easybuild/software/2023/x86-64-v3/Compiler/gcccore/proj/9.4.1/share/proj"
[[ -f "$PROJ_DATA/proj.db" ]] || { echo 'ERROR: PROJ database not found.' >&2; exit 1; }

SO="$VENV/lib/python3.12/site-packages/netCDF4/_netCDF4.cpython-312-x86_64-linux-gnu.so"
[[ -f "$SO" ]] || { echo 'ERROR: netCDF4 extension not found.' >&2; exit 1; }
if LD_PRELOAD= ldd "$SO" | grep -E 'libmpi\.so|netcdf-mpi|hdf5-mpi|not found'; then
    echo 'ERROR: netCDF4 is not linked to serial libraries.' >&2
    exit 1
fi

LD_PRELOAD= python - <<'PY'
import sys
import numpy, pandas, geopandas, rasterio, rasterstats, netCDF4, xarray
from osgeo import gdal, gdal_array
from pyproj import Transformer

assert numpy.__version__.startswith('1.26.4'), numpy.__version__
gdal.UseExceptions()
ds = gdal.GetDriverByName('MEM').Create('', 2, 2, 1, gdal.GDT_Float32)
assert ds.GetRasterBand(1).ReadAsArray().shape == (2, 2)
assert all(map(numpy.isfinite, Transformer.from_crs(4326, 3857, always_xy=True).transform(-99, 19)))
print('STEP 11 ENVIRONMENT: PASS')
print('Python:', sys.executable)
print('NumPy:', numpy.__version__, 'netCDF4:', netCDF4.__version__)
PY

echo "Installed: $VENV"
