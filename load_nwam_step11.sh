#!/bin/bash

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    echo "ERROR: Source this script."
    exit 1
fi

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

export PROJ_DATA="/cvmfs/soft.computecanada.ca/easybuild/software/2023/x86-64-v3/Compiler/gcccore/proj/9.4.1/share/proj"



python -c \
    'import numpy, geopandas, rasterio, rasterstats, netCDF4, xarray; from osgeo import gdal_array' || return 1


echo "STEP 11 ENVIRONMENT: PASS"
