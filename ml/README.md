# ResQ Flood Risk ML Pipeline

Data preparation, training scripts, evaluation notebooks, and exported model artifacts for Kollam / Ashtamudi flood-risk classification.

## Design Notes
- Keep training datasets, notebooks, and heavy model artifacts isolated in `ml/`.
- Serve predictions through `backend/` (`FloodRiskInfo` response) so low-end mobile devices stay lightweight and offline-resilient.
