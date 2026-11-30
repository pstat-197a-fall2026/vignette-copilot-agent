"""Codex-authored independent audit; standard-library Python, run from example root.

Reconstructs training pairs and metrics from saved artifacts, independently of R.
This is reviewer evidence, not Copilot-generated recommender implementation.
"""
import csv
import math
from collections import Counter, defaultdict
from pathlib import Path


def read(name):
    with Path(name).open(newline="") as stream:
        return list(csv.DictReader(stream))


def close(actual, expected):
    assert math.isclose(float(actual), expected, abs_tol=1e-12), (actual, expected)


pairs = read("data/processed/user_game_interactions.csv")
holdout = read("outputs/tables/holdout_split_manifest.csv")
keys = {(r["user_id"], r["game_name"]) for r in pairs}
heldkeys = {(r["user_id"], r["game_name"]) for r in holdout}
assert len(keys) == len(pairs) == 70474
assert len(heldkeys) == len(holdout) and heldkeys <= keys
trainkeys = keys - heldkeys
catalog = {g for _, g in trainkeys}
held = defaultdict(set)
seen = defaultdict(set)
history = Counter(u for u, _ in keys)
for u, g in heldkeys:
    held[u].add(g)
for u, g in trainkeys:
    seen[u].add(g)
assert len(held) == 300
for u in held:
    assert history[u] >= 5
    assert len(held[u]) == max(1, int(.2 * history[u]))
    assert len(seen[u]) >= 2 and not held[u] & seen[u]

rankings = defaultdict(list)
for r in read("outputs/tables/evaluation_ranked_lists.csv"):
    rankings[r["model"], r["user_id"]].append((int(r["rank"]), r["game_name"]))
metrics = read("outputs/tables/evaluation_per_user_metrics.csv")
assert len(metrics) == 900
assert len({(r["model"], r["user_id"]) for r in metrics}) == 900
model_metrics = defaultdict(list)
recommended = defaultdict(set)
popularity = Counter(g for _, g in trainkeys)
for r in metrics:
    model, u = r["model"], r["user_id"]
    assert u in held
    entries = sorted(rankings[model, u])
    assert [i for i, _ in entries] == list(range(1, len(entries)+1))
    games = [g for _, g in entries]
    assert len(games) <= 10 and len(games) == len(set(games))
    assert set(games) <= catalog and not set(games) & seen[u]
    if model == "popularity":
        expected = sorted(catalog - seen[u], key=lambda g: (-popularity[g], g))[:10]
        assert games == expected
    hits = sum(g in held[u] for g in games)
    recall = hits / len(held[u])
    precision = hits / 10
    dcg = sum(1 / math.log2(i+2) for i, g in enumerate(games) if g in held[u])
    ideal = sum(1 / math.log2(i+2) for i in range(min(10, len(held[u]))))
    ndcg = dcg / ideal
    unsupported = len(held[u] - catalog)
    for name, value in [("heldout_count", len(held[u])), ("unsupported_heldout_count", unsupported),
                        ("hits", hits), ("list_length", len(games)), ("recall_at_10", recall),
                        ("precision_at_10", precision), ("ndcg_at_10", ndcg)]:
        close(r[name], value)
    assert (r["empty_list"] == "TRUE") == (not games)
    assert (r["short_list"] == "TRUE") == (len(games) < 10)
    model_metrics[model].append((recall, precision, ndcg, len(games)<10, not games, unsupported))
    recommended[model].update(games)
for r in read("outputs/tables/evaluation_aggregate_metrics.csv"):
    rows = model_metrics[r["model"]]
    assert len(rows) == int(r["sampled_users"]) == 300
    for index, name in enumerate(["recall_at_10", "precision_at_10", "ndcg_at_10", "short_list_rate", "empty_list_rate"]):
        close(r[name], sum(x[index] for x in rows)/300)
    close(r["unsupported_heldout_count"], sum(x[5] for x in rows))
    coverage = len(recommended[r["model"]])/len(catalog)
    close(r["catalog_coverage_fraction"], coverage)
    close(r["catalog_coverage_percent"], coverage*100)
    print(f"PASS {r['model']}: 300 users, exact unseen rankings/metrics; recall={r['recall_at_10']}")
print(f"PASS split: {len(heldkeys)} heldout pairs, {len(trainkeys)} training pairs, {len(catalog)} training games")
print("PASS all 900 user/model metric rows, catalog misses, coverage, short/empty rates, and popularity ranking")
