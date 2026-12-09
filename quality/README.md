# Quality gate
Every deliverable passes `quality/gate.py` before it is shown or published. It is compared blind, in both
orders, with real competitor products (fetched at run time, never stored here) and must beat every one of them
on every critical criterion and score >= the minimum. Otherwise it is rejected with the list of gaps.
Rubrics: `rubrics.json`. Competitors: `competitors.json`.
