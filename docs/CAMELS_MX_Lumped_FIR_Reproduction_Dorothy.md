# CAMELS-MX Lumped-only Workflow Reproduction on Alliance Fir

**Original workflow:** [CAMELS-MX Lumped-only FIR Manual](https://github.com/Armanhd/NAWM-CWARHM/blob/NAWM-multibasin/docs/2_CAMELS_MX_Lumpedonly_FIR_Manual.md)  
**Reproduction branch:** `dorothy/fir-camels-mx-reproduction`  
**Platform:** Alliance Fir  
**Date:** December 2026

## 1. Introduction

This document records the reproduction of the CAMELS-MX lumped-only preprocessing workflow for 21 basins on Alliance Fir, following Arman's Lumped-only FIR Manual.

The lumped workflow builds on the previously completed distributed preprocessing. Existing distributed catchments, prepared ERA5 and EM-Earth forcing, and processed DEM, soil, and land-cover rasters were reused where applicable. The workflow then generated one-HRU catchments, lumped remapping weights, hourly forcing, parameter mappings, and SUMMA model input files.

This document records the modifications, execution results, validation checks, and remaining limitations, so that other CAMELS-MX team members can reproduce the workflow without repeating the debugging process.

The original scientific methods were retained unless a change is explicitly documented.

## 2. Reproduction setup

The workflow was reproduced using the `nwam-fir` environment on Alliance Fir.

Local repository:

```text
/project/6102189/dorolin/Github/NAWM-CWARHM-MX
```

This is my working directory. Other users will need to update the paths in the Slurm scripts and control files for their own Fir environments.

The existing distributed preprocessing results were reused. The distributed workflow was not rerun as part of the lumped-only reproduction.

## 3. Workflow modifications

The following files were modified during the lumped reproduction.

| Step | Modified file | Purpose |
|---|---|---|
| Catchment preparation | `00_prepare_domain_shapefiles/run_prepare_lumped_catchments_array.sh` | Fir execution configuration |
| Forcing remapping weights | `4b_remapping/2_forcing/run_create_lumped_forcing_remapping_array.sh` | Fir paths and task execution |
| ERA5 remapping | `4b_remapping/2_forcing/run_remap_ERA5_lumped_array.sh` | Fir execution configuration |
| EM-Earth remapping | `4b_remapping/2_forcing/run_remap_EM_Earth_lumped_array.sh` | Fir execution configuration |
| Monthly forcing combination | `4b_remapping/2_forcing/3_combine_forcing_for_SUMMA_lumped.py` | Match existing remapped forcing filenames |
| Forcing combination runner | `4b_remapping/2_forcing/run_combine_forcing_lumped_array.sh` | Fir execution configuration |
| Hourly forcing concatenation | `3a_forcing/4_concat_summa_forcing/run_concat_summa_forcing_one_hru_array.sh` | Fir execution configuration |
| Parameter remapping | `4b_remapping/1_topo/run_lumped_HRU_parameter_remapping_array.sh` | Fir execution configuration |
| SUMMA model input generation | `5_model_input/run_lumped_SUMMA_model_input_generation_array.sh` | Fir execution configuration |

The exact changes should be reviewed using the Git diff for this commit. Path changes and file naming corrections were made to support the existing Fir outputs.

## 4. Reproduction results

The lumped preprocessing workflow was run for 21 CAMELS-MX basins, building on previously completed distributed results.

The following lumped SUMMA input files were generated for MX_1023:

```text
outputs/domain_MX_1023/lumped/settings/SUMMA/attributes.nc
outputs/domain_MX_1023/lumped/settings/SUMMA/coldState.nc
outputs/domain_MX_1023/lumped/settings/SUMMA/trialParams.nc
outputs/domain_MX_1023/lumped/settings/SUMMA/fileManager.txt
outputs/domain_MX_1023/lumped/settings/SUMMA/forcingFileList.txt
```

The one-HRU/one-GRU structure was checked during preprocessing. Final checks of file consistency, forcing coverage, and model execution should be documented separately.

These preprocessing results do not imply that SUMMA simulations have been completed.

## 5. Known issues and remaining work

### Monthly forcing filenames

The lumped forcing combination step needed to read the actual date-based monthly files produced by the remapping stage. The file discovery logic was updated to match those outputs.

### Fir-specific paths

Some scripts and control files use absolute paths specific to my Fir checkout. These must be updated when the workflow is reproduced in another directory.

### Spatial attributes

Step 11, spatial attribute extraction, remains incomplete. Several required geospatial source datasets are currently referenced through inaccessible paths. This step requires compatible source data and a separate validation run.

## 6. Related documentation

- [Original lumped-only Fir manual](https://github.com/Armanhd/NAWM-CWARHM/blob/NAWM-multibasin/docs/2_CAMELS_MX_Lumpedonly_FIR_Manual.md)
- `CAMELS_MX_FIR_Reproduction_Dorothy.md` — earlier distributed workflow reproduction and Fir modifications.
