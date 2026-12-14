"""Synthetic Medicaid-style eligibility and claims data (all made up).

Produces three CSVs: members (eligibility spans), providers, claims.
Patterns are seeded on purpose (seasonal ER visits, one provider with a
high denial rate, claims paid with lag) so the SQL has real stories to find.
"""
from __future__ import annotations

import argparse
import random
from datetime import date, timedelta
from pathlib import Path

import pandas as pd

COUNTIES = ["Maricopa", "Pima", "Pinal", "Yavapai", "Coconino", "Mohave"]
PLANS = ["Adult Expansion", "Children", "Aged/Blind/Disabled", "Pregnancy"]
SERVICE = {  # category: (share, avg allowed)
    "Office Visit": (0.42, 140),
    "Pharmacy": (0.25, 95),
    "Lab": (0.12, 60),
    "Emergency Room": (0.09, 1450),
    "Inpatient": (0.03, 11800),
    "Behavioral Health": (0.09, 210),
}
DENIAL_REASONS = ["Not eligible on DOS", "Missing prior auth", "Duplicate claim", "Invalid diagnosis code"]


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--members", type=int, default=20000)
    ap.add_argument("--seed", type=int, default=11)
    ap.add_argument("--out", default="data")
    a = ap.parse_args()
    rng = random.Random(a.seed)
    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)

    start, end = date(2025, 1, 1), date(2025, 12, 31)

    members = []
    for m in range(1, a.members + 1):
        eff = start + timedelta(days=rng.choice([0, 0, 0, rng.randint(0, 300)]))
        term = min(end, eff + timedelta(days=rng.randint(90, 500)))
        members.append(
            {
                "member_id": f"M{m:06d}",
                "plan": rng.choices(PLANS, weights=[45, 35, 12, 8])[0],
                "county": rng.choices(COUNTIES, weights=[55, 18, 8, 7, 6, 6])[0],
                "age_band": rng.choice(["0-17", "18-34", "35-49", "50-64", "65+"]),
                "eligibility_start": eff.isoformat(),
                "eligibility_end": term.isoformat(),
            }
        )
    mem = pd.DataFrame(members)

    providers = [
        {"provider_id": f"P{p:04d}", "provider_type": rng.choice(["Clinic", "Hospital", "Pharmacy", "Lab", "BH Agency"]),
         "county": rng.choice(COUNTIES)}
        for p in range(1, 301)
    ]
    prov = pd.DataFrame(providers)
    problem_provider = "P0042"  # seeded: high denial rate

    cats, shares = zip(*[(k, v[0]) for k, v in SERVICE.items()])
    claims = []
    cid = 0
    for row in mem.itertuples():
        eff, term = date.fromisoformat(row.eligibility_start), date.fromisoformat(row.eligibility_end)
        n = rng.randint(0, 14)
        for _ in range(n):
            cat = rng.choices(cats, weights=shares)[0]
            dos = eff + timedelta(days=rng.randint(0, max(0, (term - eff).days)))
            # winter bump: half of Dec-Feb ER visits generate a second visit
            extra = cat == "Emergency Room" and dos.month in (1, 2, 12) and rng.random() < 0.5
            for _rep in range(2 if extra else 1):
                cid += 1
                pid = problem_provider if rng.random() < 0.02 else rng.choice(prov["provider_id"].tolist())
                allowed = round(max(5, rng.gauss(SERVICE[cat][1], SERVICE[cat][1] * 0.35)), 2)
                denied = rng.random() < (0.38 if pid == problem_provider else 0.06)
                lag = rng.choice([7, 14, 21, 30, 45, 60, 90])
                claims.append(
                    {
                        "claim_id": f"C{cid:08d}",
                        "member_id": row.member_id,
                        "provider_id": pid,
                        "service_category": cat,
                        "service_date": dos.isoformat(),
                        "paid_date": (dos + timedelta(days=lag)).isoformat(),
                        "billed_amount": round(allowed * rng.uniform(1.2, 2.5), 2),
                        "allowed_amount": allowed,
                        "paid_amount": 0.0 if denied else allowed,
                        "claim_status": "DENIED" if denied else "PAID",
                        "denial_reason": rng.choice(DENIAL_REASONS) if denied else None,
                    }
                )
    clm = pd.DataFrame(claims)

    mem.to_csv(out / "members.csv", index=False)
    prov.to_csv(out / "providers.csv", index=False)
    clm.to_csv(out / "claims.csv", index=False)
    print(f"members={len(mem):,} providers={len(prov)} claims={len(clm):,}")


if __name__ == "__main__":
    main()
