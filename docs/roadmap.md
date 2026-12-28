# Roadmap

These changes follow the four already planned in `openspec/changes/`. Each one is proposed only when the changes it depends on are done, because `build-spike` is likely to change the later plans.

| # | Change | Depends on | Purpose |
|---|---|---|---|
| 5 | `oci-foundation` | `oci-tenancy-baseline` (4) | Create the Oracle compartments, quotas, network, storage buckets and GitHub login. Before storing a secret in `oci-watch`, make sure that an agent can't reach it by merging its own workflow. Before any job can start a build, test live that an agent can't approve a job waiting on `oci-build`. |
| 6 | `cost-guards` | `oci-foundation` (5) | Remove expired build machines automatically, block new ones when a budget alert fires, and test the cost caps. No build machine may launch before this is live and tested. |
| 7 | `build-spike` | `cost-guards` (6) | Prove that LineageOS builds on Oracle Cloud, and measure time, disk and memory. |
| 8 | `build-pipeline` | `build-spike` (7) | Build in rounds, with run types, retries that skip finished phones, and collection of the results. |
| 9 | `signing-and-release` | `build-pipeline` (8) | Sign builds locally, release the same files that were tested, and split large downloads. |
| 10 | `cost-report` | `build-pipeline` (8) | Publish what the builds actually cost. |
| 11 | `three-phones` | `build-pipeline` (8), `signing-and-release` (9) | Add the OnePlus 8 and 8 Pro to the OnePlus 8T. |
| 12 | `second-rom` | `three-phones` (11) | Build a second ROM privately. Publishing isn't enabled yet. |
