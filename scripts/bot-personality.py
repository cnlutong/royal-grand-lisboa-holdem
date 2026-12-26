#!/usr/bin/env python3
"""Aggregate the raw decision experiment. No production service or player records."""
import argparse
import csv
import json
import math
from collections import Counter, defaultdict
from pathlib import Path
from random import Random

SEEDS = [1903, 3121, 4621, 5653, 9001]
NAMES = ["郑浩南", "山鸭", "陈瑶", "大润发", "李国荣", "深田很美", "三下有芽", "随机对照"]
LEVELS = {"Easy": "简单", "Normal": "普通", "Hard": "困难"}
ACTIONS = {"Fold":"弃","Check":"过","Call":"跟","Raise":"加","Allin":"全押"}
# (player, comparator, group, metric, threshold in percentage points)
CONTRASTS = [
    (0, 5, "strong", "强牌主动", 8),
    (1, 0, "late", "后位开加", 8),
    (2, 4, "middle", "中牌小注", 8),
    (3, 2, "deep", "深筹大注", 15),
    (1, 4, "tilt", "受挫变化", 0),
    (5, 0, "strong", "强牌过牌", 8),
    (6, 0, "weak", "低权益主动", 6),
]


def read_grid(path):
    grid = defaultdict(dict)
    times = defaultdict(list)
    actions = defaultdict(Counter)
    with path.open() as source:
        for record in csv.DictReader(source):
            level, role = record["level"], int(record["player"])
            seed, group, trial = int(record["seed"]), record["group"], int(record["id"])
            key = (level, seed, group, trial)
            sample = grid[key]
            if role in sample or (sample and sample["spot"] != record["spot"]):
                raise ValueError(f"unpaired sample {key}")
            sample["spot"] = record["spot"]
            action = record["action"]
            sample[role] = (action, int(record["amount"]), record["tilted"])
            times[level, role].append(int(record["ns"]))
            actions[level, role][action] += 1
    if len(grid) != 18000 or any(len(row)!=9 for row in grid.values()):
        raise ValueError("expected 18,000 matched cases with 8 decisions each")
    return grid, times, actions


def active(action):
    return int(action in ("Raise","Allin"))


def observation(move, metric):
    action, amount, tilted = move
    if metric == "受挫变化":
        return active(action), active(tilted)
    if metric in ("中牌小注","深筹大注"):
        if action != "Raise":
            return 0, 0
        return int(amount < 120 if metric=="中牌小注" else amount >= 180), 1
    if metric=="强牌过牌":
        return int(action=="Check"), 1
    return active(action), 1


def aggregate(rows, mood):
    # Rows are the original matched units. Keep both denominators when
    # bootstrapping conditional bet sizes, including checks on either side.
    totals = [0,0,0,0]
    for values, count in Counter(rows).items():
        for i, value in enumerate(values):
            totals[i] += count*value
    a,b,c,d = totals
    if mood:
        rates = (100 * abs(b-a)/len(rows),100 * abs(d-c)/len(rows))
        counts = (f"{a}→{b}/{len(rows)}",f"{c}→{d}/{len(rows)}")
    else:
        rates = 100*a/b,100*c/d
        counts = f"{a}/{b}",f"{c}/{d}"
    return rates[0]-rates[1], rates, counts


def interval(rows, mood):
    gen = Random(5569907)
    values = sorted(aggregate(gen.choices(rows, k=len(rows)), mood)[0] for _ in range(2000))
    return values[49], values[1949]


def subset(grid, level, group):
    for (lev, seed, category, trial), row in grid.items():
        if lev != level:
            continue
        if category==group or (group=="deep" and category in ("middle","weak","strong")) or (group=="tilt" and row[1][2]):
            yield seed,trial,row


def percentile(values, p):
    return sorted(values)[math.ceil(len(values)*p/100)-1]/1000


def report(path, grid, times, actions, stability):
    failures=[]
    with path.open("w") as out:
        def line(text=""):
            print(text,file=out)
        line("# 七人牌风实测")
        line()
        line("实验条件、重跑命令与初版问题见 [README](README.md)。每档每人 6,000 个初始情绪中性的决策。"
             "小注与大注分母仅包括主动下注。变化行记录受挫前后主动次数，差值用两人的变化绝对值相减。"
             "种子依次为 1903、3121、4621、5653、9001。差值、区间和分组差值单位均为百分点。")
        for level, title in LEVELS.items():
            line(f"\n## {title}\n")
            line("|行为|角色|对照|差值|配对 95% 区间|五组差值|判断|")
            line("|---|---|---|---:|---|---|---|")
            for a,b,group,metric,threshold in CONTRASTS:
                mood = group=="tilt"
                buckets=defaultdict(list)
                for seed,_,row in subset(grid,level,group):
                    buckets[seed].append(observation(row[a],metric)+observation(row[b],metric))
                all_rows=[pair for seed in SEEDS for pair in buckets[seed]]
                by_seed=[aggregate(buckets[seed],mood)[0] for seed in SEEDS]
                gap,rates,counts=aggregate(all_rows,mood)
                low,high=interval(all_rows,mood)
                ok=(gap>0 and low>0 and sum(d>0 for d in by_seed)>=4)
                if level=="Normal":
                    ok=ok and gap>=threshold and (not mood or rates[1]<=5) and min(int(s.split("/")[-1]) for s in counts)>=300
                status=("达标" if level=="Normal" else "同向") if ok else "复查"
                if not ok:
                    failures.append(title+metric)
                seed_text=" / ".join(f"{d:.1f}" for d in by_seed)
                row_text="|".join(f"{NAMES[role]} {count} ({rate:.1f}%)" for role,count,rate in zip((a,b),counts,rates))
                line(f"|{metric}|{row_text}|{gap:.1f}|[{low:.1f}, {high:.1f}]|{seed_text}|{status}|")
            turn = [row for _,_,row in subset(grid,level,"turn")]
            line("\n转牌强牌面对下注后的反加注次数为 " + "，".join(f"{NAMES[i]} {sum(active(r[i][0]) for r in turn)}/{len(turn)}" for i in [5,0]) + "。此项仅观察。")
            line("\n|角色|弃|过|跟|加或首注|全押|P50 μs|P95 μs|P99 μs|")
            line("|---|--:|--:|--:|--:|--:|--:|--:|--:|")
            for i,name in enumerate(NAMES):
                counts="|".join(str(actions[level,i][act]) for act in ACTIONS)
                time="|".join(f"{percentile(times[level,i],p):.1f}" for p in (50,95,99))
                line(f"|{name}|{counts}|{time}|")
            control=percentile(times[level,7],95)
            pooled=percentile([v for i in range(7) for v in times[level,i]],95)
            overhead=100*(pooled/control-1)
            line(f"\n角色合计 42,000 次，P95 {pooled:.1f} μs。随机对照 6,000 次，P95 {control:.1f} μs。差 {overhead:+.1f}%。")
            if overhead>10:
                failures.append(title+"耗时")
        line("\n## 连续 50 手\n")
        line(f"两种节奏各 {stability['hands']} 手，每档 {stability['turns']} 个行动含陪练。每手检查筹码差额 0，"
             "无负筹码。按手号比对每次行动、座位、金额和底池，两档一致。"
             "最后一列单独模拟输掉 60 BB 后第 0、1、5、10、50 手的 tilt。后续各手净变化为零。")
        line("\n|角色|弃|过|跟|加或首注|全押|峰值 tilt|独立回落序列|")
        line("|---|--:|--:|--:|--:|--:|--:|---|")
        for i,counts in enumerate(stability["counts"]):
            sequence=" → ".join(f"{v:.4g}" for v in stability["decay"][i])
            line(f"|{NAMES[i]}|{'|'.join(map(str,counts))}|{stability['peakTilt'][i]:.3f}|{sequence}|")
    return failures


def booklet(grid, directory, participant=0):
    # Six fixed, unfiltered windows. No fitted examples, hidden cards or identities.
    items=[
        ("late",1,0,"同在后位，前面没人加注，谁更爱开加？"),
        ("strong",5,0,"翻牌拿到强牌且可过牌，谁更常慢打？"),
        ("middle",2,4,"中等牌力时，谁下注更常小于半池？"),
        ("deep",3,2,"深筹码时，谁更常下到四分之三池或更高？"),
        ("weak",6,0,"牌力较弱时，谁更常主动下注？"),
        ("tilt",1,4,"同样输掉一个大池后，谁变得更主动？"),
    ]
    # Assign partners the opposite side of each question. Keep the same
    # matched observations across variants and reshuffle the question order.
    gen = Random(769921)
    windows = {}
    for group, *_ in items:
        candidates = list(subset(grid, "Normal", group))
        gen.shuffle(candidates)
        windows[group] = candidates[:24]
    order = Random(609471 + participant // 2)
    items = order.sample(items, len(items))
    while True:
        sides = order.sample(["左", "右"]*3, 6)
        if any(a == b for a,b in zip(sides,sides[1:])):
            break
    if participant % 2:
        sides = ["左" if s=="右" else "右" for s in sides]
    directory.mkdir(parents=True, exist_ok=True)
    with (directory/"blind.md").open("w") as form, (directory/"answers.md").open("w") as key:
        print(f"# 匿名对照题 · {participant+1:02}\n\n每题两列按手一一对应，同一手两人面对相同局面。每题只选左或右。"
              "每次起始筹码 2,400，大小盲 20/10。翻牌例底池均为 240。翻前标注加至总额，"
              "翻牌标注新增下注额。过牌记「过」。箭头前后为同一条件下输掉大池前后的动作。\n",file=form)
        print(f"# 仅主持人阅读 · {participant+1:02}\n\n参与者只查看对应编号的 blind.md。每人独立作答，再询问是否感到机械、像作弊或全押过多，"
              "记录原话和题号。至少 6 人，每人 6 题，合计至少 27/36 且每组对比至少 4/6。按括号中的组名汇总。\n",file=key)
        for i,((group,a,b,title),side) in enumerate(zip(items,sides),1):
            print(f"## {i}　{title}\n\n|手|左|右|\n|--:|---|---|",file=form)
            print(f"{i}. {side}，{NAMES[a]} 对 {NAMES[b]}（{group}）。",file=key)
            for n,(_,_,row) in enumerate(windows[group],1):
                def display(role):
                    action,amount,tilted=row[role]
                    if group=="tilt":
                        return ACTIONS[action]+"→"+ACTIONS[tilted]
                    return ("加至" if group=="late" else "下")+str(amount) if action=="Raise" else ACTIONS[action]
                l,r=(a,b) if side=="左" else (b,a)
                print(f"|{n}|{display(l)}|{display(r)}|",file=form)
            print("\n选择 ____　判断依据 ____________________",file=form)
            if i < 6:
                print(file=form)


def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("logs",type=Path,help="directory with bots-trials.csv and bots-stability.json")
    parser.add_argument("output",type=Path,help="report directory")
    parser.add_argument("--variants", type=Path, help="write all six counterbalanced packets in this directory")
    args=parser.parse_args()
    args.output.mkdir(parents=True,exist_ok=True)
    data=read_grid(args.logs/"bots-trials.csv")
    stability=json.loads((args.logs/"bots-stability.json").read_text())
    failures=report(args.output/"results.md",*data,stability)
    booklet(data[0],args.output)
    if args.variants:
        for i in range(6):
            booklet(data[0], args.variants / f"{i+1:02}", i)
    if failures:
        raise SystemExit("FAIL "+", ".join(failures))
    print("PASS 7 roles × 3 difficulties, 5 seeds, paired bootstrap 2000, P95")


if __name__=="__main__":
    main()
