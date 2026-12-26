#!/usr/bin/env python3
"""离线生成六人真人试玩表或按主持人材料计分。不会写入验收台账。"""
import argparse
import csv
import json
from pathlib import Path
import re
from statistics import median
import sys
import unicodedata

ROOT = Path(__file__).resolve().parents[1]
FORMS = ROOT / "client-godot/build/table-close/bots/forms"
GUIDE = ROOT / "docs/implementation/table-next/reports/playtest.md"
IDS = [f"{i:02}" for i in range(1, 7)]
GROUPS = ["新手", "熟悉"]
QUESTIONS = [f"题{i}" for i in range(1, 11)]
SETUP = ["设备", "字号", "音量", "触感", "画质"]
SCENES = ["连续弃牌", "突然再加注", "本人短筹码", "全押跑牌"]
INCIDENTS = ["误触", "漏听", "未及撤销", "错认金额", "超时", "未授权扣款", "复现换位误触", "决策时限缩短"]
BLOCKERS = ["未授权扣款", "复现换位误触", "决策时限缩短"]
PACE = (["编号", "经验", "顺序", "条件", "成年", *SETUP, "按执行单同条件", "时限秒",
         "六人手数", "九人手数", "默认局间复测手数", *SCENES, *QUESTIONS, *INCIDENTS,
         "事件记录", "舒适度", "电影感", "旧版电影感", "来得及", "原话"])
FLAGS = ["机械感", "像作弊", "全押过多"]
BLIND = ["编号", "成年", "独立无提示", *QUESTIONS[:6], *[f"依据{i}" for i in range(1, 7)],
         *FLAGS, "反馈题号", "复现记录", "原话"]
# Question order differs between forms. Check each group against its prompt.
PROMPTS = {"late": "后位", "strong": "慢打", "middle": "小于半池", "deep": "四分之三池",
           "weak": "牌力较弱", "tilt": "大池后"}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def replay_key():
    rows = re.findall(r"^\|([0-9]+)\|([^|]+)\|([^|]+)\|([^|]+)\|$", GUIDE.read_text(encoding="utf-8"), re.M)
    require([int(r[0]) for r in rows] == list(range(1, 11)), "主持人核分表必须按序包含十题")
    return [r[1:] for r in rows]


def answer_keys(forms):
    result, samples = {}, {}
    left = dict.fromkeys(PROMPTS, 0)
    for pid in IDS:
        directory = forms / pid
        key = (directory / "answers.md").read_text(encoding="utf-8")
        booklet = (directory / "blind.md").read_text(encoding="utf-8")
        require(key.split("\n")[0] == "# 仅主持人阅读 · " + pid and
                booklet.split("\n")[0] == "# 匿名对照题 · " + pid, f"{pid} 题本或答案编号不符")
        answers = re.findall(r"^([0-9]+)\. ([左右])，[^\n]+（([a-z]+)）。$", key, re.M)
        blocks = re.split(r"^## ", booklet, flags=re.M)[1:]
        require(len(blocks) == len(answers) == 6 and {a[2] for a in answers} == set(PROMPTS),
                f"{pid} 缺题或重复对比组")
        result[pid] = {}
        for n, (block, (number, side, group)) in enumerate(zip(blocks, answers), 1):
            title = block.split("\n")[0]
            hands = re.findall(r"^\|([0-9]+)\|([^|\n]+)\|([^|\n]+)\|$", block, re.M)
            require(number == str(n) and title.startswith(number + "　") and PROMPTS[group] in title
                    and [int(h[0]) for h in hands] == list(range(1, 25)), f"{pid} 第 {n} 题与答案错配或手数异常")
            # The six booklets share the same 24 pairs, mirrored per answer key.
            pairs = [(a, b) if side == "左" else (b, a) for _, a, b in hands]
            require(samples.setdefault(group, pairs) == pairs, f"{pid} 第 {n} 题与其他题本的样本或答案不一致")
            left[group] += side == "左"
            result[pid][f"题{n}"] = group, side
    require(set(left.values()) == {3}, "每组对比的六份题本应各有三次在左、三次在右")
    return result


def assignments(variant):
    for i, pid in enumerate(IDS):
        order = ["正常", variant]
        if (i % 2 == 1) != (variant == "B"):
            order.reverse()
        for mode in order:
            yield {"编号": pid, "经验": GROUPS[i // 3], "顺序": "→".join(order), "条件": mode}


INSTRUCTIONS = """# 主持人回填说明

仅录成年人使用虚拟筹码的匿名实测。以 UTF-8 CSV 保存，编号列按文本导入。复印整套表另存后填写，不向参与者展示答案。所有计分输入均须来自同一轮，不能补造缺答。

- pace-A.csv 先按预排顺序完成。需要 B 时另填 pace-B.csv，反转顺序并重新测正常，保留 A 原始记录。每轮六人各两行。电影感对照同机同音量完整一手，旧新顺序交错。旧版电影感仅正常行填，其他单元格均必填。
- 成年、触感、按执行单同条件、四种场景、来得及、独立无提示与三项牌风反馈填 是 或 否。按执行单同条件包括相同设备设置、固定盲注筹码难度和局间、同类牌面、独立无提示回放。音量 0–100，时限 30 秒，手数和事件次数填非负整数，评分填 1–5。无事件填 无，有事件记录手号、街、座位、时点、角色动作或超时原因。决策时限缩短填发生次数。
- 每题填 上一动作|当前行动者|本人应付，竖线分隔。按 reports/playtest.md 核分表规范化口述，不提示参与者。例为 甲跟 40|乙|20，全押。无须再跟填 0，必须全押要注明。未答某问填 不知道。三问全对才得一分。原始逐题口述另存并保留原话。
- B03.csv 每人一行，仅让本人看对应编号的 blind.md。每题填 左 或 右，记录逐题判断依据。独立作答后访谈。若有负面反馈，填题号（如 1、3）和复现过程及结论。无反馈时这两栏填 无。
- 从仓库根执行 python3 scripts/score-table-playtest.py score 回填目录 A。B 和 B03 分别换用对应代号。退出码 0 表示该表量化门槛达到，1 表示未达，2 表示材料不全或不合法。不得据此自动签收或选定上线参数。
- 主持人另核对原始记录、同机设置、固定脚本实际确认窗缩短至少 20%、无决策时间缩短及负面反馈复现。自动计分不证明参与者身份、设备实测或真人体验真实。
"""


def template(directory, forms):
    replay_key()
    answer_keys(forms)
    sheets = [(f"pace-{v}.csv", PACE, assignments(v)) for v in ("A", "B")]
    sheets.append(("B03.csv", BLIND, ({"编号": p} for p in IDS)))
    directory.mkdir(parents=True, exist_ok=True)
    guide = directory / "填写说明.md"
    require(not guide.exists() and all(not (directory / s[0]).exists() for s in sheets), "拒绝覆盖已有回填表")
    for filename, fields, rows in sheets:
        with (directory / filename).open("x", encoding="utf-8-sig", newline="") as stream:
            writer = csv.DictWriter(stream, fieldnames=fields)
            writer.writeheader()
            writer.writerows(rows)
    with guide.open("x", encoding="utf-8") as stream:
        stream.write(INSTRUCTIONS)
    return {"状态": "空白模板，真人待验", "目录": str(directory)}


def read_rows(path, fields):
    with path.open(encoding="utf-8-sig", newline="") as stream:
        reader = csv.reader(stream, strict=True)
        require(next(reader, None) == fields, f"{path.name} 表头不匹配")
        for cells in reader:
            location = f"{path.name} 第 {reader.line_num} 行"
            require(len(cells) == len(fields), f"{location} 列数不正确")
            row = dict(zip(fields, (v.strip() for v in cells)))
            for key, value in row.items():
                if key != "旧版电影感" or row["条件"] == "正常":
                    require(value, f"{location} 未填 {key}")
            require(row["编号"] in IDS and row["成年"] == "是", f"{location} 编号或成年确认无效")
            yield row


def integer(row, key, low=0, high=None):
    value = row[key]
    require(re.fullmatch(r"[0-9]+", value) and int(value) >= low and (high is None or int(value) <= high),
            f"{row['编号']} {key} 非法或超出范围")
    return int(value)


def yes(row, key):
    require(row[key] in ("是", "否"), f"{row['编号']} {key} 请填是或否")
    return row[key] == "是"


def normalize(answer):
    text = unicodedata.normalize("NFKC", answer)
    text = re.sub(r"\s+", "", text).replace("跟注", "跟").replace("加注至", "加至").replace("全下", "全押")
    text = re.sub(r"(?<=\d),(?=\d{3}(?:\D|$))", "", text)
    return text.replace(",全押", "全押")


def score_replay(row, key):
    wrong = []
    for question, correct in zip(QUESTIONS, key):
        responses = row[question].replace("｜", "|").split("|")
        require(len(responses) == 3 and all(s.strip() for s in responses), f"{row['编号']} {question} 需要三问回答")
        if list(map(normalize, responses)) != list(map(normalize, correct)):
            wrong.append(question)
    return wrong


def score_pace(directory, variant):
    key = replay_key()
    expected = {(r["编号"], r["条件"]): r for r in assignments(variant)}
    rows, wrong, failures = {}, {}, []
    totals = {k: 0 for k in INCIDENTS}
    for r in read_rows(directory / f"pace-{variant}.csv", PACE):
        pid, mode = ident = r["编号"], r["条件"]
        require(ident in expected and ident not in rows, f"{ident} 编号条件重复或错档")
        require(all(r[k] == v for k, v in expected[ident].items()), f"{ident} 分组或顺序不符")
        rows[ident] = r
        integer(r, "音量", 0, 100)
        yes(r, "触感")
        yes(r, "来得及")
        for field in ["舒适度", "电影感"]:
            integer(r, field, 1, 5)
        if mode == "正常":
            integer(r, "旧版电影感", 1, 5)
        else:
            require(not r["旧版电影感"], f"{ident} 极速行不填旧版电影感")
        for field, least in [("六人手数", 6), ("九人手数", 2), ("默认局间复测手数", 1)]:
            integer(r, field, least)
        require(all([yes(r, flag) for flag in SCENES + ["按执行单同条件"]]), f"{ident} 条件未确认或需加手")
        if integer(r, "时限秒") != 30:
            failures.append(f"{ident} 时限非30秒")
        counts = {k: integer(r, k) for k in INCIDENTS}
        require(counts["复现换位误触"] <= counts["误触"], f"{ident} 换位误触数超过误触数")
        require(not any(counts.values()) or r["事件记录"] != "无", f"{ident} 缺事件记录")
        for k, count in counts.items():
            totals[k] += count
        wrong[ident] = score_replay(r, key)
        if len(wrong[ident]) > 2:
            failures.append(f"{pid} {mode} 个人不足8/10")
    require(rows.keys() == expected.keys(), "每组须三人，每人须有正常和极速各一行")
    for pid in IDS:
        require(all(rows[pid, "正常"][k] == rows[pid, variant][k] for k in SETUP), f"{pid} 两档设备设置不一致")
    groups = {}
    for mode in ["正常", variant]:
        for group in GROUPS:
            hits = sum(10 - len(wrong[k]) for k, r in rows.items() if k[1] == mode and r["经验"] == group)
            groups[group + mode] = f"{hits}/30"
            if hits < 27:
                failures.append(group + mode + " 组不足90%")
    normal = [rows[p, "正常"] for p in IDS]
    fast = [rows[p, variant] for p in IDS]
    cinema = median(int(r["电影感"]) for r in normal)
    old = median(int(r["旧版电影感"]) for r in normal)
    comfort = median(int(r["舒适度"]) for r in fast)
    ready = sum(yes(r, "来得及") for r in fast)
    if cinema < 4 or cinema < old:
        failures.append("正常电影感中位数不足4或低于旧版")
    if comfort < 4:
        failures.append("极速舒适度中位数不足4")
    if ready < 5:
        failures.append("来得及不足5/6")
    failures.extend(k for k in BLOCKERS if totals[k])
    return {"项目": variant, "人数": len(IDS), "逐人错题": {p + m: w for (p, m), w in wrong.items()},
            "分组正确": groups, "极速舒适度中位数": comfort, "来得及人数": ready, "正常电影感中位数": cinema,
            "旧版电影感中位数": old, "事件合计": totals, "未达项": failures}


def score_blind(directory, forms):
    keys = answer_keys(forms)
    hits = dict.fromkeys(PROMPTS, 0)
    scores, feedback = {}, {}
    for r in read_rows(directory / "B03.csv", BLIND):
        pid = r["编号"]
        require(pid not in scores and yes(r, "独立无提示"), f"{pid} 重复编号或未独立作答")
        scores[pid] = 0
        for question, (group, side) in keys[pid].items():
            require(r[question] in ("左", "右"), f"{pid} {question} 只能选左或右")
            scores[pid] += r[question] == side
            hits[group] += r[question] == side
        flags = [k for k in FLAGS if yes(r, k)]
        if flags:
            require(re.fullmatch(r"[1-6](?:[、,，][1-6])*", r["反馈题号"]) and r["复现记录"] != "无",
                    f"{pid} 缺反馈题号或复现记录")
            feedback[pid] = flags
        else:
            require(r["反馈题号"] == r["复现记录"] == "无", f"{pid} 反馈标记与记录不一致")
    require(scores.keys() == keys.keys(), "B03 须有六名独立参与者")
    failures = [g + " 不足4/6" for g, count in hits.items() if count < 4]
    if sum(scores.values()) < 27:
        failures.append("总分不足27/36")
    return {"项目": "B03", "人数": len(scores), "逐人正确": scores, "各对比正确": hits,
            "总正确": sum(scores.values()), "需复核反馈": feedback, "未达项": failures}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--forms", type=Path, default=FORMS, help="包含 01 至 06 题本目录")
    cmd = parser.add_subparsers(dest="action", required=True)
    for action in ("template", "score"):
        sub = cmd.add_parser(action)
        sub.add_argument("directory", type=Path)
        if action == "score":
            sub.add_argument("part", choices=["A", "B", "B03"])
    args = parser.parse_args()
    try:
        if args.action == "template":
            result = template(args.directory, args.forms)
        else:
            if args.part == "B03":
                result = score_blind(args.directory, args.forms)
            else:
                result = score_pace(args.directory, args.part)
                if args.part == "B":
                    previous = score_pace(args.directory, "A")
                    result["A原始未达项"] = previous["未达项"]
                    result["未达项"].extend("A记录有" + k for k in BLOCKERS if previous["事件合计"][k])
            result["本表量化门槛"] = "未达" if result["未达项"] else "达到，待人工核实原始记录"
        print(json.dumps(result, ensure_ascii=False, indent=2))
        return int(bool(result.get("未达项")))
    except (OSError, ValueError, csv.Error) as error:
        print("待验，材料无效或不完整。", error, file=sys.stderr)
        return 2


if __name__ == "__main__":
    sys.exit(main())
