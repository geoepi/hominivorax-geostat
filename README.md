<img align="right" width="106" src="https://raw.githubusercontent.com/geoepi/hominivorax-geostat/main/hom_geostat_hex.png" alt="Hominivorax Geostat">

# New World screwworm invasion dynamics

`hominivorax-geostat` combines weekly surveillance reports and environmental data to estimate where local conditions could support New World screwworm (*Cochliomyia hominivorax*) and how far the invasion had progressed. The model accounts for geographic differences in reporting opportunity.

**[Explore the weekly maps](https://geoepi.github.io/hominivorax-geostat/)** · [Article DOI](https://doi.org/10.1093/jee/toag381) · [Get the paper’s code](https://osf.io/uvqmw/files/gk9db) · [Browse the archive](https://doi.org/10.17605/OSF.IO/UVQMW)

> **Paper version and current development**  
> GitHub hosts the actively maintained workflow. It has changed since the analysis reported in the paper and will continue to evolve. Use the [archived code](https://osf.io/uvqmw/files/gk9db) and [supporting files](https://osf.io/uvqmw/overview) for the paper. For work based on the current repository, record the Git commit, configuration, and input versions.

## Read the maps

Start with [**week 30 of 2024**](https://geoepi.github.io/hominivorax-geostat/?week=2024-W30#maps) in Figure 6B. The model identified favorable conditions across much of the United States while the estimated invasion remained concentrated in Central America. The two maps answer different questions.

| Weekly surface | What it shows | Archived GeoTIFFs |
| --- | --- | --- |
| Potential abundance | The intensity the model estimates under local conditions, regardless of whether screwworm had arrived. | [Potential abundance](https://osf.io/uvqmw/files/byz47) |
| Estimated spread | The model’s reconstruction of infestation intensity for that week. | [Estimated spread](https://osf.io/uvqmw/files/jvxun) |

Both maps use modeled detections per 625 km² for the week. High potential alone cannot establish presence. A missing report cannot establish absence. The spread map describes historical intensity and does not measure movement speed.

Figure 5 summarizes the same comparison across latitude and time. Figure 7 maps the longest uninterrupted period above the paper’s intensity threshold. The [updated RPI map](https://geoepi.github.io/hominivorax-geostat/#rpi) is a later version of that figure. A [Reproductive Persistence Index](https://geoepi.github.io/hominivorax-geostat/guide.html#persistence) of 4 corresponds to 12 consecutive weeks under the paper’s 21-day generation assumption.

## Explore the methods

- **Follow the analysis** in the [methods diagram](https://github.com/geoepi/hominivorax-geostat/blob/main/docs/methods-flowchart.md) and [illustrated R walkthrough](https://geoepi.github.io/hominivorax-geostat/simulation.html).
- **Work with public data** using the [simulated detections](https://osf.io/uvqmw/files/2aj5h), [study boundaries](https://osf.io/uvqmw/files/zsnq4), and weekly maps. The original premise locations are confidential. Refitting the original model requires authorized access to those records.
- **Use the current workflow** for model fitting, validation, temperature-masked predictions, and persistence summaries. See the [model overview](https://github.com/geoepi/hominivorax-geostat/blob/main/docs/model-workflow-overview.md), [interpretation guide](https://github.com/geoepi/hominivorax-geostat/blob/main/docs/interpretation-guide.md), [operator guide](https://github.com/geoepi/hominivorax-geostat/blob/main/docs/user-workflow.md), and [technical documentation](https://github.com/geoepi/hominivorax-geostat/blob/main/docs/README.md).

## Cite the study

John Humphreys, Melanie Boudreau, Amy Hudson, Annakate Schatz, Chad Fautt, Paul Hickner, Kaitlin McDonald, Benjamin Golas, Alex Arp, Kim Lohmeyer, and Lee Cohnstaedt. In press. **[Disentangling Observation and Ecological Processes to Infer Invasion Dynamics in New World Screwworm](https://doi.org/10.1093/jee/toag381)**. *Journal of Economic Entomology*. <https://doi.org/10.1093/jee/toag381>

**Code and data archive** · <https://doi.org/10.17605/OSF.IO/UVQMW>  
**Paper code** · [code_disentangling_nww_2026-10-12.zip](https://osf.io/uvqmw/files/gk9db), version 1, October 12, 2026.
