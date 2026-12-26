#!/usr/bin/env python3
"""Synthetic data confined to TemporaryDirectory. Never read or write a participant's answers."""
import csv
import importlib.util
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

SCRIPT = Path(__file__).with_name("score-table-playtest.py")
spec = importlib.util.spec_from_file_location("scorer", SCRIPT)
score = importlib.util.module_from_spec(spec)
sys.dont_write_bytecode = True
spec.loader.exec_module(score)


class SurveyTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.directory = Path(tmp.name)
        self.forms = self.directory / "forms"
        # Deliberately rotate question order and mirror answers across participants.
        for i, pid in enumerate(score.IDS):
            folder = self.forms / pid
            folder.mkdir(parents=True)
            keys = [f"# 仅主持人阅读 · {pid}"]
            questions = [f"# 匿名对照题 · {pid}"]
            for n in range(1, 7):
                group = list(score.PROMPTS)[(n + i) % 6]
                side = "左右"[n%2]
                keys.append(f"{n}. {side}，甲 对 乙（{group}）。")
                questions.append(f"## {n}　{score.PROMPTS[group]}")
                actions = "过|下50" if side == "左" else "下50|过"
                questions.extend(f"|{j}|{actions}|" for j in range(1, 25))
            for name, lines in [("blind", questions), ("answers", keys)]:
                (folder / f"{name}.md").write_text("\n".join(lines), encoding="utf-8")
        score.template(self.directory, self.forms)
        self.pace = self.filled("A")
        self.keys = score.answer_keys(self.forms)

    def cli(self, part):
        return subprocess.run([sys.executable, "-B", SCRIPT, "--forms", self.forms, "score", self.directory, part],
                              capture_output=True, text=True, timeout=10)

    def filled(self, variant):
        answers = {"题" + str(i): "|".join(a) for i, a in enumerate(score.replay_key(), 1)}
        rows = list(score.assignments(variant))
        for r in rows:
            r.update(answers)
            r.update({k: "是" for k in score.SCENES})
            r.update({k: "0" for k in score.INCIDENTS})
            r.update(成年="是", 设备="模拟设备", 字号="标准", 音量="60", 触感="否", 画质="标准",
                     按执行单同条件="是", 时限秒="30", 六人手数="6", 九人手数="2", 默认局间复测手数="1",
                     事件记录="无", 舒适度="4", 电影感="4", 来得及="是", 原话="模拟记录",
                     旧版电影感="4" if r["条件"] == "正常" else "")
        return rows

    def write(self, name, rows, fields=score.PACE):
        with (self.directory / name).open("w", newline="", encoding="utf-8") as f:
            writer = csv.DictWriter(f, fieldnames=fields)
            writer.writeheader()
            writer.writerows(rows)

    def pace_result(self):
        self.write("pace-A.csv", self.pace)
        return score.score_pace(self.directory, "A")

    def blind(self, misses):
        rows = []
        for pid, key in self.keys.items():
            row = {field: "测试" for field in score.BLIND}
            row.update(编号=pid, 成年="是", 独立无提示="是", 机械感="否", 像作弊="否", 全押过多="否",
                       反馈题号="无", 复现记录="无")
            for q, (group, side) in key.items():
                if int(pid) <= misses.get(group, 0):
                    side = "左" if side == "右" else "右"
                row[q] = side
            rows.append(row)
        self.write("B03.csv", rows, score.BLIND)
        return rows

    def test_blank_forms_invalid_and_never_overwritten(self):
        for part in ("A", "B", "B03"):
            self.assertEqual(self.cli(part).returncode, 2)
        with self.assertRaises(ValueError):
            score.template(self.directory, self.forms)

    def test_exact_pace_boundaries(self):
        for r in self.pace:
            pid = int(r["编号"])
            r["题3"] = "不清楚|李国荣|150，全押"
            if r["条件"] == "A":
                r["舒适度"] = "3" if pid <= 3 else "5"
                r["来得及"] = "否" if pid == 6 else "是"
        result = self.pace_result()
        self.assertEqual(result["未达项"], [])
        self.assertEqual(set(result["分组正确"].values()), {"27/30"})
        self.assertEqual(result["极速舒适度中位数"], 4)
        self.assertEqual(result["来得及人数"], 5)
        self.assertEqual(self.cli("A").returncode, 0)

    def test_three_answers_one_point_all_in_required(self):
        r = self.pace[0]
        r["题10"] = "山鸭全下1700|本人|1700全押"
        r["题3"] = "大润发全押2000|李国荣|150"
        r["题8"] = "深田很美全押2000|李国荣|150，全押"
        result = self.pace_result()
        self.assertEqual(result["逐人错题"]["01正常"], ["题3", "题8"])
        self.assertFalse(result["未达项"])
        r["题1"] = "未答|本人|20"
        result = self.pace_result()
        self.assertEqual(result["分组正确"]["新手正常"], "27/30")
        self.assertTrue(result["未达项"])

    def test_group_cutoff_applies_separately_to_each_mode(self):
        for r in self.pace:
            if r["编号"] in ("01", "02") and r["条件"] == "A":
                r["题1"] = r["题2"] = "不记得|不记得|不记得"
        result = self.pace_result()
        self.assertEqual(result["分组正确"]["新手A"], "26/30")
        self.assertEqual(result["未达项"], ["新手A 组不足90%"])

    def test_medians_old_comparison_and_five_of_six(self):
        for field, mode, value, count in [("舒适度","A","3",3), ("电影感","正常","3",3),
                                          ("旧版电影感","正常","5",3), ("来得及","A","否",2)]:
            self.pace = self.filled("A")
            for r in [r for r in self.pace if r["条件"] == mode][:count]:
                r[field] = value
            self.assertTrue(self.pace_result()["未达项"], field)

    def test_safety_blocks_regardless_of_high_scores(self):
        for field in ("未授权扣款","复现换位误触","决策时限缩短","时限秒"):
            self.pace = self.filled("A")
            self.pace[0].update(误触="1", 事件记录="虚拟局面")
            self.pace[0][field] = "1"
            self.assertTrue(self.pace_result()["未达项"], field)
        self.assertEqual(self.cli("A").returncode, 1)

    def test_reject_unqualified_or_malformed_records(self):
        for field, value in [("成年","否"), ("经验","熟悉"), ("六人手数","5"), ("九人手数","1"),
                             ("默认局间复测手数","0"), ("来得及","大概"), ("画质","高"), ("时限秒","30.0"),
                             ("舒适度","6"), ("漏听","-1"), ("超时","1"), ("本人短筹码","否"),
                             ("原话","  "), ("题3","甲||20"), ("顺序","A→正常")]:
            with self.subTest(field=field), self.assertRaises(ValueError):
                self.pace = self.filled("A")
                self.pace[0][field] = value
                self.pace_result()

    def test_missing_duplicate_and_wrong_header(self):
        self.pace.pop()
        with self.assertRaises(ValueError):
            self.pace_result()
        self.pace.append(self.pace[0])
        with self.assertRaises(ValueError):
            self.pace_result()
        self.write("pace-A.csv", self.pace, score.PACE + ["多余"])
        self.assertEqual(self.cli("A").returncode, 2)

    def test_b_retains_failed_a_and_reverses_order(self):
        self.write("pace-B.csv", self.filled("B"))
        self.assertEqual(self.cli("B").returncode, 2)
        self.pace[1].update(舒适度="1")
        for r in self.pace:
            r["来得及"] = "否"
        self.assertTrue(self.pace_result()["未达项"])
        run = self.cli("B")
        self.assertEqual(run.returncode, 0, run.stderr)
        self.assertEqual(json.loads(run.stdout)["项目"], "B")
        self.assertNotEqual(self.filled("B")[0]["条件"], self.pace[0]["条件"])
        self.pace[0].update(未授权扣款="1", 事件记录="仅测试")
        self.pace_result()
        self.assertEqual(self.cli("B").returncode, 1)

    def test_blind_swapped_answer_must_match_mirrored_samples(self):
        path = self.forms / "02" / "answers.md"
        path.write_text(path.read_text(encoding="utf-8").replace("1. 右", "1. 左"), encoding="utf-8")
        with self.assertRaises(ValueError):
            score.answer_keys(self.forms)

    def test_blind_exact_27_and_each_4_with_reshuffle(self):
        self.blind({"late":2,"strong":2,"middle":2,"deep":1,"weak":1,"tilt":1})
        r = score.score_blind(self.directory, self.forms)
        self.assertEqual(r["总正确"], 27)
        self.assertEqual(r["各对比正确"]["late"], 4)
        self.assertFalse(r["未达项"])

    def test_blind_total_and_each_contrast_are_independent(self):
        self.blind({"deep":3})
        self.assertEqual(score.score_blind(self.directory,self.forms)["未达项"], ["deep 不足4/6"])
        self.blind({"late":2,"strong":2,"middle":2,"deep":2,"weak":1,"tilt":1})
        self.assertEqual(score.score_blind(self.directory,self.forms)["未达项"], ["总分不足27/36"])

    def test_blind_feedback_and_invalid_answer(self):
        rows = self.blind({})
        rows[0]["机械感"] = "是"
        self.write("B03.csv", rows, score.BLIND)
        self.assertEqual(self.cli("B03").returncode, 2)
        rows[0].update(反馈题号="2、4", 复现记录="仅测试")
        self.write("B03.csv", rows, score.BLIND)
        self.assertEqual(score.score_blind(self.directory,self.forms)["需复核反馈"], {"01":["机械感"]})
        rows[0]["题3"] = "A"
        self.write("B03.csv", rows, score.BLIND)
        self.assertEqual(self.cli("B03").returncode, 2)

    def test_mismatched_form_and_missing_hand(self):
        for name in ("blind", "answers"):
            path = self.forms / "02" / (name+".md")
            old = path.read_text(encoding="utf-8")
            path.write_text(old.replace("|24|过|下50|","") if name=="blind" else old.replace(" · 02"," · 01"),
                            encoding="utf-8")
            with self.assertRaises(ValueError):
                score.answer_keys(self.forms)
            path.write_text(old, encoding="utf-8")


if __name__ == "__main__":
    unittest.main()
