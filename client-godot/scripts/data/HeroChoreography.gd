class_name HeroChoreography
extends RefCounted

## AAA Multi-Variant Stance, Emotion Expression & Ultimate Choreography Library
## Designed for zero-warping rigid-skull PBR characters (all 9 heroes: 0..7 & 99 Chief Dealer):
##   - 3 distinct grounded Idle Stances per character (27 stances total)
##   - 6 Emotion categories x 3 distinct multi-keyframe variants each (18 expression acts)
##   - 3 distinct 5-beat Ultimate choreographies per character (27 signature ultimates)
##   - Spontaneous living idle fidgets so characters feel alive in Home & Lobby!

const EMOTION_LIST: Array[String] = ["smug", "happy", "angry", "shock", "think", "lose"]

const EMOTION_LABELS := {
	"smug": "挑衅",
	"happy": "得意",
	"angry": "威压",
	"shock": "震惊",
	"think": "读牌",
	"lose": "不甘",
}

const EMOTION_META := {
	"smug":  {"emote": "spark", "color": Color("#ffcf3a"), "voice": "raise"},
	"happy": {"emote": "music", "color": Color("#ffe278"), "voice": "win1"},
	"angry": {"emote": "anger", "color": Color("#ff2a3c"), "voice": "bigraise"},
	"shock": {"emote": "bang",  "color": Color("#ff9a2e"), "voice": "think"},
	"think": {"emote": "think", "color": Color("#7ac4ff"), "voice": "think"},
	"lose":  {"emote": "drop",  "color": Color("#6e94d8"), "voice": "lose"},
}


## Returns the 3 bespoke Idle Stance variants for a character.
static func get_idle_stances(hid: int) -> Array[Dictionary]:
	match hid:
		0:
			# 0 龙哥 — 濠江龙头
			return [
				{
					"name": "大佬坐庄",
					"breath_spd": 1.48, "sway_amp": 0.75, "twist_amp": 1.5,
					"bones": {
						"hips": Vector3(0.0, 9.0, -1.2),
						"thighL": Vector3(0.0, -5.0, 1.2), "thighR": Vector3(0.0, -5.0, 1.2),
						"spine": Vector3(0.0, -2.5, 0.8), "chest": Vector3(-1.5, -4.5, 0.6),
						"neck": Vector3(-0.8, -2.0, -0.6), "head": Vector3(-1.4, -3.5, -1.0),
						"shoulderR": Vector3(-8.0, 3.0, -10.0), "elbowR": Vector3(-18.0, 0.0, -4.0), "handR": Vector3(5.0, 0.0, -4.0),
						"shoulderL": Vector3(3.0, -2.0, 11.0), "elbowL": Vector3(-10.0, 0.0, 4.0), "handL": Vector3(3.0, 0.0, 4.0),
					},
				},
				{
					"name": "巡场审视",
					"breath_spd": 1.35, "sway_amp": 0.95, "twist_amp": 2.2,
					"bones": {
						"hips": Vector3(0.0, -8.5, 1.4),
						"thighL": Vector3(0.0, 4.5, -1.4), "thighR": Vector3(0.0, 4.5, -1.4),
						"spine": Vector3(-1.0, 3.0, -0.8), "chest": Vector3(-2.5, 5.0, -0.8),
						"neck": Vector3(-1.2, 2.2, 0.5), "head": Vector3(-2.0, 4.0, 0.8),
						"shoulderL": Vector3(-10.0, -4.0, 9.0), "elbowL": Vector3(-22.0, 0.0, 6.0), "handL": Vector3(6.0, 0.0, 4.0),
						"shoulderR": Vector3(5.0, 2.0, -11.0), "elbowR": Vector3(-12.0, 0.0, -4.0), "handR": Vector3(4.0, 0.0, -4.0),
					},
				},
				{
					"name": "整襟威仪",
					"breath_spd": 1.62, "sway_amp": 0.65, "twist_amp": 1.3,
					"bones": {
						"hips": Vector3(1.0, 5.0, -0.8),
						"thighL": Vector3(0.0, -2.5, 0.8), "thighR": Vector3(0.0, -2.5, 0.8),
						"spine": Vector3(-1.5, -1.5, 0.5), "chest": Vector3(-2.5, -3.0, 0.5),
						"neck": Vector3(-0.5, -1.2, -1.0), "head": Vector3(-1.0, -2.2, -1.6),
						"shoulderR": Vector3(-20.0, 6.0, -6.0), "elbowR": Vector3(-34.0, 0.0, -10.0), "handR": Vector3(10.0, 0.0, -6.0),
						"shoulderL": Vector3(4.0, -2.0, 10.0), "elbowL": Vector3(-14.0, 0.0, 4.0), "handL": Vector3(4.0, 0.0, 4.0),
					},
				},
			]
		1:
			# 1 刃 — 修罗刺青
			return [
				{
					"name": "居合蓄势",
					"breath_spd": 1.50, "sway_amp": 0.70, "twist_amp": 1.6,
					"bones": {
						"hips": Vector3(2.0, -11.0, 1.2),
						"thighL": Vector3(0.0, 5.5, -1.2), "thighR": Vector3(0.0, 5.5, -1.2),
						"spine": Vector3(2.0, 3.5, -0.8), "chest": Vector3(2.5, 5.5, -0.8),
						"neck": Vector3(-1.2, 2.5, -0.8), "head": Vector3(-2.2, 4.8, -1.4),
						"shoulderL": Vector3(-10.0, -4.0, 9.0), "elbowL": Vector3(-22.0, 0.0, 6.0), "handL": Vector3(6.0, 0.0, 4.0),
						"shoulderR": Vector3(4.0, 2.0, -11.0), "elbowR": Vector3(-12.0, 0.0, -4.0), "handR": Vector3(4.0, 0.0, -4.0),
					},
				},
				{
					"name": "冷眼戒备",
					"breath_spd": 1.32, "sway_amp": 0.55, "twist_amp": 1.2,
					"bones": {
						"hips": Vector3(1.0, 9.0, -1.0),
						"thighL": Vector3(0.0, -4.5, 1.0), "thighR": Vector3(0.0, -4.5, 1.0),
						"spine": Vector3(1.5, -3.0, 0.6), "chest": Vector3(1.8, -4.5, 0.6),
						"neck": Vector3(-1.5, -2.5, 1.0), "head": Vector3(-2.5, -4.2, 1.8),
						"shoulderR": Vector3(-16.0, 5.0, -8.0), "elbowR": Vector3(-28.0, 0.0, -8.0), "handR": Vector3(8.0, 0.0, -5.0),
						"shoulderL": Vector3(4.0, -2.0, 10.0), "elbowL": Vector3(-12.0, 0.0, 4.0), "handL": Vector3(4.0, 0.0, 4.0),
					},
				},
				{
					"name": "暗影肃立",
					"breath_spd": 1.25, "sway_amp": 0.60, "twist_amp": 1.4,
					"bones": {
						"hips": Vector3(0.0, -5.0, 0.6),
						"thighL": Vector3(0.0, 2.5, -0.6), "thighR": Vector3(0.0, 2.5, -0.6),
						"spine": Vector3(-1.0, 2.0, -0.4), "chest": Vector3(-1.5, 3.0, -0.4),
						"neck": Vector3(1.5, 1.2, -0.6), "head": Vector3(2.8, 2.0, -1.0),
						"shoulderL": Vector3(-4.0, -2.0, 11.0), "elbowL": Vector3(-14.0, 0.0, 4.0), "handL": Vector3(4.0, 0.0, 4.0),
						"shoulderR": Vector3(-4.0, 2.0, -11.0), "elbowR": Vector3(-14.0, 0.0, -4.0), "handR": Vector3(4.0, 0.0, -4.0),
					},
				},
			]
		2:
			# 2 蝶姐 — 血蝶夫人
			return [
				{
					"name": "慵懒魅姿",
					"breath_spd": 1.78, "sway_amp": 1.45, "twist_amp": 2.2,
					"bones": {
						"hips": Vector3(0.0, -10.0, 2.4),
						"thighL": Vector3(0.0, 5.0, -2.4), "thighR": Vector3(0.0, 5.0, -2.4),
						"spine": Vector3(0.0, 3.5, -1.3), "chest": Vector3(-1.5, 5.0, -1.3),
						"neck": Vector3(0.8, -2.2, 1.6), "head": Vector3(1.2, -3.8, 2.8),
						"shoulderR": Vector3(-8.0, 3.0, -10.0), "elbowR": Vector3(-16.0, 0.0, -5.0), "handR": Vector3(6.0, 0.0, -5.0),
						"shoulderL": Vector3(3.0, -2.0, 11.0), "elbowL": Vector3(-10.0, 0.0, 4.0), "handL": Vector3(4.0, 0.0, 5.0),
					},
				},
				{
					"name": "掩唇轻笑",
					"breath_spd": 1.92, "sway_amp": 1.25, "twist_amp": 1.9,
					"bones": {
						"hips": Vector3(0.0, 8.5, -2.0),
						"thighL": Vector3(0.0, -4.2, 2.0), "thighR": Vector3(0.0, -4.2, 2.0),
						"spine": Vector3(0.5, -3.0, 1.1), "chest": Vector3(-1.0, -4.5, 1.1),
						"neck": Vector3(0.5, 2.0, -1.8), "head": Vector3(1.0, 3.5, -3.0),
						"shoulderR": Vector3(-24.0, 8.0, -6.0), "elbowR": Vector3(-36.0, 0.0, -10.0), "handR": Vector3(12.0, 0.0, -8.0),
						"shoulderL": Vector3(4.0, -2.0, 11.0), "elbowL": Vector3(-14.0, 0.0, 5.0), "handL": Vector3(6.0, 0.0, 6.0),
					},
				},
				{
					"name": "回眸撩人",
					"breath_spd": 1.68, "sway_amp": 1.55, "twist_amp": 2.5,
					"bones": {
						"hips": Vector3(0.0, -14.0, 2.6),
						"thighL": Vector3(0.0, 7.0, -2.6), "thighR": Vector3(0.0, 7.0, -2.6),
						"spine": Vector3(-1.0, -3.0, -1.4), "chest": Vector3(-2.0, -5.0, -1.4),
						"neck": Vector3(-0.6, 5.0, 1.4), "head": Vector3(-1.0, 9.0, 2.4),
						"shoulderL": Vector3(-12.0, -4.0, 9.0), "elbowL": Vector3(-20.0, 0.0, 6.0), "handL": Vector3(8.0, 0.0, 6.0),
						"shoulderR": Vector3(4.0, 2.0, -10.0), "elbowR": Vector3(-12.0, 0.0, -4.0), "handR": Vector3(5.0, 0.0, -5.0),
					},
				},
			]
		3:
			# 3 红玫 — 双枪赌后
			return [
				{
					"name": "热辣枪手",
					"breath_spd": 2.05, "sway_amp": 1.45, "twist_amp": 2.4,
					"bones": {
						"hips": Vector3(0.0, 10.0, -2.4),
						"thighL": Vector3(0.0, -5.0, 2.4), "thighR": Vector3(0.0, -5.0, 2.4),
						"spine": Vector3(0.0, -3.5, 1.3), "chest": Vector3(-1.5, -5.0, 1.3),
						"neck": Vector3(0.6, 2.5, -1.6), "head": Vector3(1.0, 4.2, -2.8),
						"shoulderR": Vector3(-9.0, 3.0, -9.0), "elbowR": Vector3(-18.0, 0.0, -5.0), "handR": Vector3(6.0, 0.0, -4.0),
						"shoulderL": Vector3(-3.0, -3.0, 10.0), "elbowL": Vector3(-12.0, 0.0, 4.0), "handL": Vector3(5.0, 0.0, 4.0),
					},
				},
				{
					"name": "双套待发",
					"breath_spd": 1.90, "sway_amp": 1.15, "twist_amp": 1.8,
					"bones": {
						"hips": Vector3(2.0, -8.0, 1.8),
						"thighL": Vector3(0.0, 4.0, -1.8), "thighR": Vector3(0.0, 4.0, -1.8),
						"spine": Vector3(2.0, 3.0, -1.0), "chest": Vector3(2.0, 4.5, -1.0),
						"neck": Vector3(-1.0, -2.0, 1.2), "head": Vector3(-1.8, -3.5, 2.2),
						"shoulderL": Vector3(4.0, -3.0, 9.0), "elbowL": Vector3(-18.0, 0.0, 6.0), "handL": Vector3(8.0, 0.0, 4.0),
						"shoulderR": Vector3(4.0, 3.0, -9.0), "elbowR": Vector3(-18.0, 0.0, -6.0), "handR": Vector3(8.0, 0.0, -4.0),
					},
				},
				{
					"name": "张扬挑衅",
					"breath_spd": 2.15, "sway_amp": 1.60, "twist_amp": 2.6,
					"bones": {
						"hips": Vector3(-1.0, 12.0, -2.6),
						"thighL": Vector3(0.0, -6.0, 2.6), "thighR": Vector3(0.0, -6.0, 2.6),
						"spine": Vector3(-2.0, -4.0, 1.5), "chest": Vector3(-3.0, -5.5, 1.5),
						"neck": Vector3(-1.2, 2.5, -1.8), "head": Vector3(-2.0, 4.5, -3.2),
						"shoulderR": Vector3(-22.0, 6.0, -7.0), "elbowR": Vector3(-32.0, 0.0, -8.0), "handR": Vector3(10.0, 0.0, -6.0),
						"shoulderL": Vector3(5.0, -2.0, 10.0), "elbowL": Vector3(-14.0, 0.0, 4.0), "handL": Vector3(5.0, 0.0, 4.0),
					},
				},
			]
		5:
			# 5 白石 — 退勤赌姬（清楚系温柔 OL × 克制亢奋）
			return [
				{
					"name": "清楚立姿",
					"breath_spd": 1.68, "sway_amp": 0.95, "twist_amp": 1.6,
					"bones": {
						"hips": Vector3(0.0, -7.0, 1.5),
						"thighL": Vector3(0.0, 3.5, -1.5), "thighR": Vector3(0.0, 3.5, -1.5),
						"spine": Vector3(1.0, 2.2, -0.8), "chest": Vector3(1.0, 3.2, -0.8),
						"neck": Vector3(0.8, -1.5, 1.0), "head": Vector3(1.2, -2.5, 1.8),
						"shoulderR": Vector3(-11.0, 5.0, -8.5), "elbowR": Vector3(-22.0, 0.0, -6.0), "handR": Vector3(4.0, 0.0, -4.0),
						"shoulderL": Vector3(-9.0, -4.5, 8.5), "elbowL": Vector3(-20.0, 0.0, 6.0), "handL": Vector3(4.0, 0.0, 4.0),
					},
				},
				{
					"name": "暗数心跳",
					"breath_spd": 2.05, "sway_amp": 1.15, "twist_amp": 1.8,
					"bones": {
						"hips": Vector3(0.0, 7.5, -1.6),
						"thighL": Vector3(0.0, -3.8, 1.6), "thighR": Vector3(0.0, -3.8, 1.6),
						"spine": Vector3(1.5, -2.5, 0.9), "chest": Vector3(1.5, -3.5, 0.9),
						"neck": Vector3(1.0, 1.6, -1.4), "head": Vector3(1.6, 2.8, -2.4),
						"shoulderR": Vector3(-20.0, 7.0, -7.0), "elbowR": Vector3(-34.0, 0.0, -9.0), "handR": Vector3(8.0, 0.0, -6.0),
						"shoulderL": Vector3(3.0, -2.0, 10.0), "elbowL": Vector3(-14.0, 0.0, 5.0), "handL": Vector3(3.0, 0.0, 4.0),
					},
				},
				{
					"name": "轻托手账",
					"breath_spd": 1.78, "sway_amp": 1.05, "twist_amp": 1.7,
					"bones": {
						"hips": Vector3(0.0, -8.5, 1.8),
						"thighL": Vector3(0.0, 4.2, -1.8), "thighR": Vector3(0.0, 4.2, -1.8),
						"spine": Vector3(0.5, 2.8, -0.9), "chest": Vector3(0.5, 3.8, -0.9),
						"neck": Vector3(0.6, -2.0, 1.8), "head": Vector3(1.0, -3.6, 3.0),
						"shoulderL": Vector3(-18.0, -6.0, 7.5), "elbowL": Vector3(-30.0, 0.0, 8.0), "handL": Vector3(6.0, 0.0, 5.0),
						"shoulderR": Vector3(3.0, 2.0, -10.0), "elbowR": Vector3(-12.0, 0.0, -4.0), "handR": Vector3(3.0, 0.0, -4.0),
					},
				},
			]
		6:
			# 6 浅田美 — 终面女王（热情主动奔放 × 眼镜 S 系掌控）
			return [
				{
					"name": "热情前倾",
					"breath_spd": 2.12, "sway_amp": 1.60, "twist_amp": 2.5,
					"bones": {
						"hips": Vector3(0.0, 11.0, -2.5),
						"thighL": Vector3(0.0, -5.5, 2.5), "thighR": Vector3(0.0, -5.5, 2.5),
						"spine": Vector3(3.0, -3.5, 1.3), "chest": Vector3(3.5, -5.0, 1.3),
						"neck": Vector3(-1.5, 2.5, -1.8), "head": Vector3(-2.5, 4.5, -3.2),
						"shoulderR": Vector3(-14.0, 5.0, -8.5), "elbowR": Vector3(-24.0, 0.0, -6.0), "handR": Vector3(6.0, 0.0, -5.0),
						"shoulderL": Vector3(4.0, -2.5, 10.5), "elbowL": Vector3(-14.0, 0.0, 5.0), "handL": Vector3(5.0, 0.0, 5.0),
					},
				},
				{
					"name": "推镜审视",
					"breath_spd": 1.98, "sway_amp": 1.45, "twist_amp": 2.3,
					"bones": {
						"hips": Vector3(0.0, -10.5, 2.4),
						"thighL": Vector3(0.0, 5.2, -2.4), "thighR": Vector3(0.0, 5.2, -2.4),
						"spine": Vector3(1.5, 3.2, -1.2), "chest": Vector3(1.5, 4.8, -1.2),
						"neck": Vector3(-1.0, -2.2, 2.2), "head": Vector3(-1.8, -4.0, 3.8),
						"shoulderR": Vector3(-28.0, 9.0, -5.5), "elbowR": Vector3(-40.0, 0.0, -10.0), "handR": Vector3(12.0, 0.0, -6.0),
						"shoulderL": Vector3(4.0, -2.5, 10.0), "elbowL": Vector3(-16.0, 0.0, 5.0), "handL": Vector3(5.0, 0.0, 5.0),
					},
				},
				{
					"name": "奔放挑衅",
					"breath_spd": 2.24, "sway_amp": 1.70, "twist_amp": 2.7,
					"bones": {
						"hips": Vector3(-1.0, 12.5, -2.8),
						"thighL": Vector3(0.0, -6.2, 2.8), "thighR": Vector3(0.0, -6.2, 2.8),
						"spine": Vector3(-1.5, -4.0, 1.5), "chest": Vector3(-2.5, -5.8, 1.5),
						"neck": Vector3(-1.2, 2.8, -2.0), "head": Vector3(-2.2, 5.0, -3.6),
						"shoulderL": Vector3(-16.0, -5.5, 8.0), "elbowL": Vector3(-26.0, 0.0, 7.0), "handL": Vector3(8.0, 0.0, 5.0),
						"shoulderR": Vector3(-10.0, 4.0, -9.0), "elbowR": Vector3(-20.0, 0.0, -6.0), "handR": Vector3(6.0, 0.0, -4.0),
					},
				},
			]
		7:
			# 7 银成文 — 静默过客（极度内向疏离 × 清醒实在韩国留学生）
			return [
				{
					"name": "静默观局",
					"breath_spd": 1.32, "sway_amp": 0.45, "twist_amp": 0.95,
					"bones": {
						"hips": Vector3(0.0, -6.5, 0.8),
						"thighL": Vector3(0.0, 3.2, -0.8), "thighR": Vector3(0.0, 3.2, -0.8),
						"spine": Vector3(1.2, 2.0, -0.5), "chest": Vector3(1.0, 3.0, -0.5),
						"neck": Vector3(1.2, -1.5, 0.6), "head": Vector3(2.0, -2.8, 1.0),
						"shoulderR": Vector3(-5.0, 2.5, -9.5), "elbowR": Vector3(-14.0, 0.0, -4.0), "handR": Vector3(3.0, 0.0, -3.0),
						"shoulderL": Vector3(2.0, -2.0, 10.0), "elbowL": Vector3(-10.0, 0.0, 4.0), "handL": Vector3(2.0, 0.0, 3.0),
					},
				},
				{
					"name": "冷雨微倾",
					"breath_spd": 1.24, "sway_amp": 0.40, "twist_amp": 0.85,
					"bones": {
						"hips": Vector3(0.0, 5.5, -0.8),
						"thighL": Vector3(0.0, -2.8, 0.8), "thighR": Vector3(0.0, -2.8, 0.8),
						"spine": Vector3(1.8, -1.8, 0.4), "chest": Vector3(1.6, -2.6, 0.4),
						"neck": Vector3(1.5, 1.4, -0.8), "head": Vector3(2.6, 2.4, -1.4),
						"shoulderL": Vector3(-8.0, -3.0, 9.0), "elbowL": Vector3(-18.0, 0.0, 5.0), "handL": Vector3(4.0, 0.0, 3.0),
						"shoulderR": Vector3(3.0, 2.0, -10.0), "elbowR": Vector3(-11.0, 0.0, -4.0), "handR": Vector3(3.0, 0.0, -3.0),
					},
				},
				{
					"name": "腕表看时",
					"breath_spd": 1.36, "sway_amp": 0.42, "twist_amp": 0.90,
					"bones": {
						"hips": Vector3(0.0, -5.0, 0.6),
						"thighL": Vector3(0.0, 2.5, -0.6), "thighR": Vector3(0.0, 2.5, -0.6),
						"spine": Vector3(1.0, 1.8, -0.4), "chest": Vector3(1.2, 2.4, -0.4),
						"neck": Vector3(2.2, 1.6, 0.6), "head": Vector3(3.6, 2.8, 1.0),
						"shoulderL": Vector3(-20.0, -6.0, 7.0), "elbowL": Vector3(-34.0, 0.0, 9.0), "handL": Vector3(8.0, 0.0, 5.0),
						"shoulderR": Vector3(2.0, 2.0, -10.0), "elbowR": Vector3(-10.0, 0.0, -4.0), "handR": Vector3(2.0, 0.0, -3.0),
					},
				},
			]
		4:
			# 4 莉莎 — 千牌荷官（下班上桌：灵动俏皮 × 飞牌优雅）
			return [
				{
					"name": "千牌俏立",
					"breath_spd": 1.92, "sway_amp": 1.38, "twist_amp": 2.1,
					"bones": {
						"hips": Vector3(0.0, -9.5, 2.2),
						"thighL": Vector3(0.0, 4.8, -2.2), "thighR": Vector3(0.0, 4.8, -2.2),
						"spine": Vector3(1.2, 3.2, -1.1), "chest": Vector3(1.0, 4.5, -1.1),
						"neck": Vector3(-0.6, -2.0, 1.6), "head": Vector3(-1.0, -3.5, 2.8),
						"shoulderR": Vector3(-16.0, 6.0, -7.5), "elbowR": Vector3(-28.0, 0.0, -7.0), "handR": Vector3(8.0, 0.0, -5.0),
						"shoulderL": Vector3(4.0, -2.5, 10.5), "elbowL": Vector3(-14.0, 0.0, 5.0), "handL": Vector3(4.0, 0.0, 4.0),
					},
				},
				{
					"name": "暗藏王牌",
					"breath_spd": 2.02, "sway_amp": 1.48, "twist_amp": 2.3,
					"bones": {
						"hips": Vector3(0.0, 9.0, -2.0),
						"thighL": Vector3(0.0, -4.5, 2.0), "thighR": Vector3(0.0, -4.5, 2.0),
						"spine": Vector3(2.0, -3.0, 1.0), "chest": Vector3(2.0, -4.2, 1.0),
						"neck": Vector3(0.6, 2.0, -1.8), "head": Vector3(1.2, 3.5, -3.2),
						"shoulderR": Vector3(-24.0, 8.0, -6.5), "elbowR": Vector3(-36.0, 0.0, -9.0), "handR": Vector3(12.0, 0.0, -6.0),
						"shoulderL": Vector3(-8.0, -4.0, 9.0), "elbowL": Vector3(-18.0, 0.0, 6.0), "handL": Vector3(5.0, 0.0, 5.0),
					},
				},
				{
					"name": "俏皮飞吻",
					"breath_spd": 2.08, "sway_amp": 1.52, "twist_amp": 2.4,
					"bones": {
						"hips": Vector3(0.0, -11.0, 2.4),
						"thighL": Vector3(0.0, 5.5, -2.4), "thighR": Vector3(0.0, 5.5, -2.4),
						"spine": Vector3(-1.2, 3.8, -1.2), "chest": Vector3(-1.8, 5.0, -1.2),
						"neck": Vector3(0.6, -2.4, 2.2), "head": Vector3(1.0, -4.2, 3.8),
						"shoulderL": Vector3(-20.0, -6.0, 7.5), "elbowL": Vector3(-30.0, 0.0, 8.0), "handL": Vector3(8.0, 0.0, 6.0),
						"shoulderR": Vector3(4.0, 2.0, -10.0), "elbowR": Vector3(-14.0, 0.0, -4.0), "handR": Vector3(5.0, 0.0, -4.0),
					},
				},
			]
		_:
			# 99 首席荷官 莉莎（皇家新葡京晚宴主桌当值：典雅从容 × 俏皮灵动 × 贵气控场）
			return [
				{
					"name": "荷官优雅",
					"breath_spd": 1.92, "sway_amp": 1.65, "twist_amp": 2.4,
					"bones": {
						"hips": Vector3(0.0, -9.0, 2.2),
						"thighL": Vector3(0.0, 4.5, -2.2), "thighR": Vector3(0.0, 4.5, -2.2),
						"spine": Vector3(1.5, 3.2, -1.1), "chest": Vector3(1.5, 4.5, -1.1),
						"neck": Vector3(-0.6, -2.2, 1.8), "head": Vector3(-1.2, -4.0, 3.2),
						"shoulderR": Vector3(-14.0, 5.0, -8.5), "elbowR": Vector3(-24.0, 0.0, -6.5), "handR": Vector3(6.0, 0.0, -5.0),
						"shoulderL": Vector3(4.0, -2.5, 10.5), "elbowL": Vector3(-16.0, 0.0, 5.5), "handL": Vector3(5.0, 0.0, 4.5),
					},
				},
				{
					"name": "甜美致意",
					"breath_spd": 2.05, "sway_amp": 1.85, "twist_amp": 2.6,
					"bones": {
						"hips": Vector3(0.0, 9.5, -2.2),
						"thighL": Vector3(0.0, -4.8, 2.2), "thighR": Vector3(0.0, -4.8, 2.2),
						"spine": Vector3(2.4, -3.2, 1.2), "chest": Vector3(2.4, -4.4, 1.2),
						"neck": Vector3(0.8, 2.4, -2.2), "head": Vector3(1.4, 4.2, -3.8),
						"shoulderR": Vector3(-22.0, 7.0, -6.5), "elbowR": Vector3(-32.0, 0.0, -9.0), "handR": Vector3(9.0, 0.0, -5.0),
						"shoulderL": Vector3(-6.0, -3.0, 9.5), "elbowL": Vector3(-18.0, 0.0, 5.5), "handL": Vector3(5.0, 0.0, 4.5),
					},
				},
				{
					"name": "主桌控场",
					"breath_spd": 1.86, "sway_amp": 1.75, "twist_amp": 2.5,
					"bones": {
						"hips": Vector3(0.0, -10.5, 2.4),
						"thighL": Vector3(0.0, 5.2, -2.4), "thighR": Vector3(0.0, 5.2, -2.4),
						"spine": Vector3(-1.0, 3.8, -1.2), "chest": Vector3(-1.5, 5.0, -1.2),
						"neck": Vector3(0.6, -2.5, 2.0), "head": Vector3(1.0, -4.4, 3.6),
						"shoulderL": Vector3(-18.0, -6.0, 8.0), "elbowL": Vector3(-28.0, 0.0, 7.5), "handL": Vector3(7.0, 0.0, 5.5),
						"shoulderR": Vector3(-16.0, 5.5, -8.0), "elbowR": Vector3(-26.0, 0.0, -7.0), "handR": Vector3(6.0, 0.0, -5.0),
					},
				},
			]


## Returns 3 distinct multi-keyframe choreography variants for the requested emotion.
## Emotions: "smug", "happy", "angry", "shock", "think", "lose"
static func get_expression_variant(emotion: String, variant: int, is_female: bool) -> Dictionary:
	var v := posmod(variant, 3)
	var meta: Dictionary = EMOTION_META.get(emotion, EMOTION_META["smug"])
	var f_mul := 1.15 if is_female else 0.90

	match emotion:
		"smug":
			match v:
				0:
					return {
						"label": "轻蔑歪头", "emote": meta["emote"], "color": meta["color"], "voice": "raise",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.28, "bones": {"hips": Vector3(0, -10, 2.0 * f_mul), "thighL": Vector3(0, 5, -2.0 * f_mul), "thighR": Vector3(0, 5, -2.0 * f_mul), "chest": Vector3(-3, 6, -1.5), "neck": Vector3(-1.5, -3, 3.5), "head": Vector3(-3, -6, 6.5), "shoulderR": Vector3(-14, 5, -8), "elbowR": Vector3(-24, 0, -6)}},
							{"t": 0.72, "bones": {"hips": Vector3(0, -11, 2.2 * f_mul), "thighL": Vector3(0, 5.5, -2.2 * f_mul), "thighR": Vector3(0, 5.5, -2.2 * f_mul), "chest": Vector3(-4, 7, -1.5), "neck": Vector3(-2.0, -3.5, 4.0), "head": Vector3(-4, -7, 7.5), "shoulderR": Vector3(-16, 6, -7), "elbowR": Vector3(-28, 0, -8)}},
							{"t": 1.0,  "bones": {}},
						],
					}
				1:
					return {
						"label": "勾手叫阵", "emote": meta["emote"], "color": meta["color"], "voice": "bigraise",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.22, "bones": {"spine": Vector3(3, -4, 0), "chest": Vector3(3, -6, 0), "neck": Vector3(-1, 3, -1), "head": Vector3(-2, 5, -2), "shoulderR": Vector3(-28, 6, -6), "elbowR": Vector3(-20, 0, -4), "handR": Vector3(-10, 0, -4)}},
							{"t": 0.48, "bones": {"spine": Vector3(2, -5, 0), "chest": Vector3(2, -6, 0), "neck": Vector3(-1, 3, -1.5), "head": Vector3(-2, 5, -3), "shoulderR": Vector3(-32, 8, -6), "elbowR": Vector3(-38, 0, -8), "handR": Vector3(14, 0, -6)}},
							{"t": 0.74, "bones": {"spine": Vector3(2, -5, 0), "chest": Vector3(2, -6, 0), "neck": Vector3(-1, 3, -1.5), "head": Vector3(-2, 5, -3), "shoulderR": Vector3(-30, 7, -6), "elbowR": Vector3(-24, 0, -6), "handR": Vector3(-8, 0, -4)}},
							{"t": 1.0,  "bones": {}},
						],
					}
				_:
					return {
						"label": "仰首冷哼", "emote": meta["emote"], "color": meta["color"], "voice": "steal",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.25, "bones": {"spine": Vector3(-3, 5, -1), "chest": Vector3(-5, 7, -1), "neck": Vector3(-3, -3, -1.5), "head": Vector3(-6, -6, -2.5), "shoulderL": Vector3(4, -3, 12), "shoulderR": Vector3(4, 3, -12), "elbowL": Vector3(-16, 0, 6), "elbowR": Vector3(-16, 0, -6)}},
							{"t": 0.65, "bones": {"spine": Vector3(-4, 6, -1), "chest": Vector3(-6, 8, -1), "neck": Vector3(-3.5, -4, -2), "head": Vector3(-7, -8, -3.5), "shoulderL": Vector3(5, -3, 12), "shoulderR": Vector3(5, 3, -12), "elbowL": Vector3(-18, 0, 6), "elbowR": Vector3(-18, 0, -6)}},
							{"t": 1.0,  "bones": {}},
						],
					}

		"happy":
			match v:
				0:
					return {
						"label": "畅快大笑", "emote": meta["emote"], "color": meta["color"], "voice": "win1",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.22, "bones": {"spine": Vector3(-4, 0, 0), "chest": Vector3(-6, 0, 0), "neck": Vector3(-3, 0, 1.5), "head": Vector3(-6, 0, 2.5), "shoulderL": Vector3(-10, -4, 6), "shoulderR": Vector3(-10, 4, -6), "elbowL": Vector3(-20, 0, 6), "elbowR": Vector3(-20, 0, -6)}},
							{"t": 0.45, "bones": {"spine": Vector3(-2, 0, 0), "chest": Vector3(-3, 0, 0), "neck": Vector3(-1.5, 0, -1.5), "head": Vector3(-3, 0, -2.5), "shoulderL": Vector3(-14, -5, 5), "shoulderR": Vector3(-14, 5, -5), "elbowL": Vector3(-24, 0, 7), "elbowR": Vector3(-24, 0, -7)}},
							{"t": 0.68, "bones": {"spine": Vector3(-5, 0, 0), "chest": Vector3(-7, 0, 0), "neck": Vector3(-3.5, 0, 1.8), "head": Vector3(-7, 0, 3.0), "shoulderL": Vector3(-12, -4, 6), "shoulderR": Vector3(-12, 4, -6), "elbowL": Vector3(-22, 0, 6), "elbowR": Vector3(-22, 0, -6)}},
							{"t": 1.0,  "bones": {}},
						],
					}
				1:
					return {
						"label": "潇洒振臂", "emote": meta["emote"], "color": meta["color"], "voice": "win2",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.18, "bones": {"spine": Vector3(3, 4, 0), "chest": Vector3(3, 5, 0), "shoulderR": Vector3(-8, 4, -10), "elbowR": Vector3(-26, 0, -6)}},
							{"t": 0.42, "bones": {"hips": Vector3(0, -10, 2.0), "thighL": Vector3(0, 5, -2.0), "thighR": Vector3(0, 5, -2.0), "spine": Vector3(-4, -3, -1), "chest": Vector3(-5, -5, -1), "neck": Vector3(-2, 2, 2), "head": Vector3(-4, 4, 3.5), "shoulderR": Vector3(-36, 8, -6), "elbowR": Vector3(-24, 0, -8), "handR": Vector3(12, 0, -6), "shoulderL": Vector3(-14, -4, 8), "elbowL": Vector3(-18, 0, 6)}},
							{"t": 0.76, "bones": {"hips": Vector3(0, -10, 2.0), "thighL": Vector3(0, 5, -2.0), "thighR": Vector3(0, 5, -2.0), "spine": Vector3(-3, -3, -1), "chest": Vector3(-4, -4, -1), "neck": Vector3(-1.5, 2, 2), "head": Vector3(-3, 4, 3.5), "shoulderR": Vector3(-32, 6, -6), "elbowR": Vector3(-28, 0, -8), "shoulderL": Vector3(-12, -4, 8), "elbowL": Vector3(-16, 0, 6)}},
							{"t": 1.0,  "bones": {}},
						],
					}
				_:
					return {
						"label": "优雅致意", "emote": meta["emote"], "color": meta["color"], "voice": "call",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.35, "bones": {"spine": Vector3(7, 4, 0), "chest": Vector3(8, 5, 0), "neck": Vector3(3, -2, 1.5), "head": Vector3(5, -3, 2.5), "shoulderR": Vector3(-18, 8, -6), "elbowR": Vector3(-30, 0, -10), "shoulderL": Vector3(4, -3, 10), "elbowL": Vector3(-14, 0, 4)}},
							{"t": 0.70, "bones": {"spine": Vector3(5, 3, 0), "chest": Vector3(6, 4, 0), "neck": Vector3(1, -2, 2.0), "head": Vector3(2, -4, 3.5), "shoulderR": Vector3(-16, 7, -6), "elbowR": Vector3(-28, 0, -9), "shoulderL": Vector3(3, -2, 10), "elbowL": Vector3(-12, 0, 4)}},
							{"t": 1.0,  "bones": {}},
						],
					}

		"angry":
			match v:
				0:
					return {
						"label": "俯身压迫", "emote": meta["emote"], "color": meta["color"], "voice": "bigraise",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.26, "bones": {"hips": Vector3(3, 8, -1.5), "thighL": Vector3(0, -4, 1.5), "thighR": Vector3(0, -4, 1.5), "spine": Vector3(7, -4, 0.8), "chest": Vector3(8, -6, 0.8), "neck": Vector3(-3, 2, -1), "head": Vector3(-5, 4, -1.5), "shoulderL": Vector3(-12, -5, 7), "shoulderR": Vector3(-14, 5, -7), "elbowL": Vector3(-24, 0, 8), "elbowR": Vector3(-24, 0, -8)}},
							{"t": 0.74, "bones": {"hips": Vector3(3, 9, -1.5), "thighL": Vector3(0, -4.5, 1.5), "thighR": Vector3(0, -4.5, 1.5), "spine": Vector3(8, -5, 0.8), "chest": Vector3(9, -7, 0.8), "neck": Vector3(-3.5, 2.5, -1), "head": Vector3(-6, 5, -1.8), "shoulderL": Vector3(-14, -5, 7), "shoulderR": Vector3(-16, 5, -7), "elbowL": Vector3(-26, 0, 8), "elbowR": Vector3(-26, 0, -8)}},
							{"t": 1.0,  "bones": {}},
						],
					}
				1:
					return {
						"label": "挥臂震慑", "emote": meta["emote"], "color": meta["color"], "voice": "allin",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.20, "bones": {"spine": Vector3(3, -8, 0), "chest": Vector3(4, -10, 0), "shoulderR": Vector3(-26, 8, -6), "elbowR": Vector3(-32, 0, -8)}},
							{"t": 0.45, "bones": {"spine": Vector3(4, 9, 0), "chest": Vector3(5, 11, 0), "neck": Vector3(-1.5, -4, -1.2), "head": Vector3(-3, -7, -2.0), "shoulderR": Vector3(-28, -4, -10), "elbowR": Vector3(-12, 0, -4), "handR": Vector3(8, 0, -4), "shoulderL": Vector3(-10, -4, 8), "elbowL": Vector3(-20, 0, 6)}},
							{"t": 0.78, "bones": {"spine": Vector3(3, 8, 0), "chest": Vector3(4, 9, 0), "neck": Vector3(-1.5, -4, -1.0), "head": Vector3(-3, -6, -1.8), "shoulderR": Vector3(-24, -2, -10), "elbowR": Vector3(-14, 0, -4)}},
							{"t": 1.0,  "bones": {}},
						],
					}
				_:
					return {
						"label": "冷冽锁视", "emote": meta["emote"], "color": meta["color"], "voice": "lose",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.28, "bones": {"hips": Vector3(0, -12, 1.0), "thighL": Vector3(0, 6, -1.0), "thighR": Vector3(0, 6, -1.0), "spine": Vector3(2, 4, 0), "chest": Vector3(3, 6, 0), "neck": Vector3(2.5, 3, -1.5), "head": Vector3(4.5, 5, -2.5), "shoulderL": Vector3(-8, -3, 10), "shoulderR": Vector3(-8, 3, -10), "elbowL": Vector3(-20, 0, 5), "elbowR": Vector3(-20, 0, -5)}},
							{"t": 0.76, "bones": {"hips": Vector3(0, -12, 1.0), "thighL": Vector3(0, 6, -1.0), "thighR": Vector3(0, 6, -1.0), "spine": Vector3(2.5, 4, 0), "chest": Vector3(3.5, 6, 0), "neck": Vector3(3.0, 3, -1.5), "head": Vector3(5.5, 5, -2.5), "shoulderL": Vector3(-8, -3, 10), "shoulderR": Vector3(-8, 3, -10), "elbowL": Vector3(-22, 0, 5), "elbowR": Vector3(-22, 0, -5)}},
							{"t": 1.0,  "bones": {}},
						],
					}

		"shock":
			match v:
				0:
					return {
						"label": "震退后仰", "emote": meta["emote"], "color": meta["color"], "voice": "think",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.18, "bones": {"spine": Vector3(-6, 0, 0), "chest": Vector3(-8, 0, 0), "neck": Vector3(-3, 0, 1.8), "head": Vector3(-6, 0, 3.0), "shoulderL": Vector3(-16, 4, 6), "shoulderR": Vector3(-16, -4, -6), "elbowL": Vector3(-28, 0, 8), "elbowR": Vector3(-28, 0, -8)}},
							{"t": 0.52, "bones": {"spine": Vector3(-4, 0, 0), "chest": Vector3(-5, 0, 0), "neck": Vector3(-2, 0, 1.2), "head": Vector3(-4, 0, 2.2), "shoulderL": Vector3(-12, 3, 7), "shoulderR": Vector3(-12, -3, -7), "elbowL": Vector3(-24, 0, 7), "elbowR": Vector3(-24, 0, -7)}},
							{"t": 1.0,  "bones": {}},
						],
					}
				1:
					return {
						"label": "双手惊抬", "emote": meta["emote"], "color": meta["color"], "voice": "lose",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.20, "bones": {"spine": Vector3(-4, 0, 0), "chest": Vector3(-5, 0, 0), "neck": Vector3(-2, 2, -2), "head": Vector3(-3.5, 3, -3.5), "shoulderL": Vector3(-24, -6, 6), "shoulderR": Vector3(-24, 6, -6), "elbowL": Vector3(-34, 0, 10), "elbowR": Vector3(-34, 0, -10), "handL": Vector3(-10, 0, 6), "handR": Vector3(-10, 0, -6)}},
							{"t": 0.65, "bones": {"spine": Vector3(-3, 0, 0), "chest": Vector3(-3.5, 0, 0), "neck": Vector3(-1.5, 1.5, -1.5), "head": Vector3(-2.5, 2.5, -2.5), "shoulderL": Vector3(-20, -5, 7), "shoulderR": Vector3(-20, 5, -7), "elbowL": Vector3(-30, 0, 8), "elbowR": Vector3(-30, 0, -8)}},
							{"t": 1.0,  "bones": {}},
						],
					}
				_:
					return {
						"label": "急促回眸", "emote": meta["emote"], "color": meta["color"], "voice": "think",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.22, "bones": {"spine": Vector3(-2, -7, 0), "chest": Vector3(-3, -9, 0), "neck": Vector3(-1, 6, 2), "head": Vector3(-2, 11, 3.5), "shoulderL": Vector3(-14, -4, 8), "shoulderR": Vector3(-10, 4, -8), "elbowL": Vector3(-22, 0, 6), "elbowR": Vector3(-18, 0, -6)}},
							{"t": 0.68, "bones": {"spine": Vector3(-2, -6, 0), "chest": Vector3(-2.5, -8, 0), "neck": Vector3(-1, 5, 1.8), "head": Vector3(-2, 10, 3.0), "shoulderL": Vector3(-12, -3, 8), "shoulderR": Vector3(-8, 3, -8)}},
							{"t": 1.0,  "bones": {}},
						],
					}

		"think":
			match v:
				0:
					return {
						"label": "托颌沉思", "emote": meta["emote"], "color": meta["color"], "voice": "think",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.30, "bones": {"hips": Vector3(0, 6, -1.5), "thighL": Vector3(0, -3, 1.5), "thighR": Vector3(0, -3, 1.5), "spine": Vector3(2, -2, 1), "chest": Vector3(2, -3, 1), "neck": Vector3(1.5, -1.5, -2.2), "head": Vector3(3, -3, -4.0), "shoulderR": Vector3(-26, 8, -6), "elbowR": Vector3(-38, 0, -10), "handR": Vector3(10, 0, -6)}},
							{"t": 0.75, "bones": {"hips": Vector3(0, 6, -1.5), "thighL": Vector3(0, -3, 1.5), "thighR": Vector3(0, -3, 1.5), "spine": Vector3(2.5, -2, 1), "chest": Vector3(2.5, -3, 1), "neck": Vector3(2.0, -2.0, -2.6), "head": Vector3(3.5, -3.5, -4.8), "shoulderR": Vector3(-28, 8, -6), "elbowR": Vector3(-40, 0, -10), "handR": Vector3(12, 0, -6)}},
							{"t": 1.0,  "bones": {}},
						],
					}
				1:
					return {
						"label": "低首盘算", "emote": meta["emote"], "color": meta["color"], "voice": "check",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.30, "bones": {"spine": Vector3(3, 0, 0), "chest": Vector3(4, 0, 0), "neck": Vector3(3, 2, 1), "head": Vector3(5.5, 4, 2), "shoulderL": Vector3(-6, -3, 10), "shoulderR": Vector3(-6, 3, -10), "elbowL": Vector3(-18, 0, 5), "elbowR": Vector3(-18, 0, -5)}},
							{"t": 0.65, "bones": {"spine": Vector3(3, 0, 0), "chest": Vector3(4, 0, 0), "neck": Vector3(3, -2.5, -1), "head": Vector3(5.5, -4.5, -2), "shoulderL": Vector3(-6, -3, 10), "shoulderR": Vector3(-6, 3, -10), "elbowL": Vector3(-18, 0, 5), "elbowR": Vector3(-18, 0, -5)}},
							{"t": 1.0,  "bones": {}},
						],
					}
				_:
					return {
						"label": "环视读牌", "emote": meta["emote"], "color": meta["color"], "voice": "think",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.28, "bones": {"chest": Vector3(1, -5, 0), "neck": Vector3(0, -5, 1), "head": Vector3(0, -9, 1.5)}},
							{"t": 0.66, "bones": {"chest": Vector3(1, 5, 0), "neck": Vector3(0, 5, -1), "head": Vector3(0, 9, -1.5)}},
							{"t": 1.0,  "bones": {}},
						],
					}

		_: # "lose"
			match v:
				0:
					return {
						"label": "长叹垂首", "emote": meta["emote"], "color": meta["color"], "voice": "bust",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.30, "bones": {"spine": Vector3(4, 0, 0), "chest": Vector3(5, 0, 0), "neck": Vector3(3.5, 0, 1.2), "head": Vector3(6.5, 0, 2.2), "shoulderL": Vector3(6, 0, 12), "shoulderR": Vector3(6, 0, -12), "elbowL": Vector3(-6, 0, 3), "elbowR": Vector3(-6, 0, -3)}},
							{"t": 0.56, "bones": {"spine": Vector3(5, 0, 0), "chest": Vector3(6, 0, 0), "neck": Vector3(4.0, -3, -1.2), "head": Vector3(7.5, -5.5, -2.2), "shoulderL": Vector3(7, 0, 12), "shoulderR": Vector3(7, 0, -12)}},
							{"t": 0.78, "bones": {"spine": Vector3(5, 0, 0), "chest": Vector3(6, 0, 0), "neck": Vector3(4.0, 3, 1.0), "head": Vector3(7.5, 5.5, 1.8), "shoulderL": Vector3(7, 0, 12), "shoulderR": Vector3(7, 0, -12)}},
							{"t": 1.0,  "bones": {}},
						],
					}
				1:
					return {
						"label": "侧身拂袖", "emote": meta["emote"], "color": meta["color"], "voice": "fold",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.28, "bones": {"hips": Vector3(0, 14, -1.5), "thighL": Vector3(0, -7, 1.5), "thighR": Vector3(0, -7, 1.5), "spine": Vector3(-1, 5, 0), "chest": Vector3(-2, 7, 0), "neck": Vector3(0, 4, -1.5), "head": Vector3(0, 8, -2.5), "shoulderR": Vector3(-18, -6, -8), "elbowR": Vector3(-16, 0, -4)}},
							{"t": 0.72, "bones": {"hips": Vector3(0, 14, -1.5), "thighL": Vector3(0, -7, 1.5), "thighR": Vector3(0, -7, 1.5), "spine": Vector3(-1, 4, 0), "chest": Vector3(-1.5, 6, 0), "neck": Vector3(0, 4, -1.5), "head": Vector3(0, 7, -2.5), "shoulderR": Vector3(-12, -4, -10), "elbowR": Vector3(-14, 0, -4)}},
							{"t": 1.0,  "bones": {}},
						],
					}
				_:
					return {
						"label": "不甘回望", "emote": meta["emote"], "color": meta["color"], "voice": "lose",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.25, "bones": {"hips": Vector3(0, -13, 1.2), "thighL": Vector3(0, 6.5, -1.2), "thighR": Vector3(0, 6.5, -1.2), "spine": Vector3(2, -4, 0), "chest": Vector3(3, -5, 0), "neck": Vector3(1.5, 5.5, -1.2), "head": Vector3(2.8, 10.0, -2.2), "shoulderL": Vector3(-10, -4, 9), "elbowL": Vector3(-22, 0, 6)}},
							{"t": 0.74, "bones": {"hips": Vector3(0, -13, 1.2), "thighL": Vector3(0, 6.5, -1.2), "thighR": Vector3(0, 6.5, -1.2), "spine": Vector3(2.5, -4, 0), "chest": Vector3(3.5, -5, 0), "neck": Vector3(1.8, 6.0, -1.4), "head": Vector3(3.2, 11.0, -2.6), "shoulderL": Vector3(-10, -4, 9), "elbowL": Vector3(-24, 0, 6)}},
							{"t": 1.0,  "bones": {}},
						],
					}


## Returns 3 bespoke 5-beat Ultimate Choreographies per character!
static func get_ultimate_variant(hid: int, variant: int) -> Dictionary:
	var v := posmod(variant, 3)
	match hid:
		0:
			# 0 龙哥 — 濠江龙头 (3 套绝招)
			match v:
				0:
					return {
						"label": "龙威·吞金", "emote": "eye_flash", "color": Color("#ffcf3a"), "voice": "win2",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.20, "bones": {"hips": Vector3(2, -12, 1.5), "thighL": Vector3(0, 6, -1.5), "thighR": Vector3(0, 6, -1.5), "spine": Vector3(4, -5, 0), "chest": Vector3(5, -7, 0), "neck": Vector3(2, 3, 0), "head": Vector3(4, 5, 0), "shoulderR": Vector3(-14, 10, -6), "elbowR": Vector3(-30, 0, -10)}},
							{"t": 0.45, "bones": {"hips": Vector3(0, 14, -2.0), "thighL": Vector3(0, -7, 2.0), "thighR": Vector3(0, -7, 2.0), "spine": Vector3(-3, 7, 1), "chest": Vector3(-4, 10, 1), "neck": Vector3(-2, -4, -1.5), "head": Vector3(-4, -7, -2.5), "shoulderR": Vector3(-32, -8, -8), "elbowR": Vector3(-16, 0, -4), "handR": Vector3(10, 0, -6), "shoulderL": Vector3(-10, -4, 9), "elbowL": Vector3(-18, 0, 6)}},
							{"t": 0.78, "bones": {"hips": Vector3(0, 12, -1.8), "thighL": Vector3(0, -6, 1.8), "thighR": Vector3(0, -6, 1.8), "spine": Vector3(-5, 5, 1), "chest": Vector3(-7, 7, 1), "neck": Vector3(-3, -3, -2), "head": Vector3(-6, -5, -3), "shoulderR": Vector3(-26, -4, -9), "elbowR": Vector3(-22, 0, -6), "shoulderL": Vector3(4, -2, 10), "elbowL": Vector3(-14, 0, 4)}},
							{"t": 1.0,  "bones": {}},
						],
					}
				1:
					return {
						"label": "金龙噬天", "emote": "eye_flash", "color": Color("#ff9810"), "voice": "win3",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.22, "bones": {"spine": Vector3(7, 0, 0), "chest": Vector3(8, 0, 0), "neck": Vector3(3, 0, 0), "head": Vector3(5, 0, 0), "shoulderL": Vector3(-16, -8, 6), "shoulderR": Vector3(-16, 8, -6), "elbowL": Vector3(-34, 0, 10), "elbowR": Vector3(-34, 0, -10)}},
							{"t": 0.48, "bones": {"spine": Vector3(-6, 0, 0), "chest": Vector3(-8, 0, 0), "neck": Vector3(-4, 0, 0), "head": Vector3(-8, 0, 0), "shoulderL": Vector3(-28, -10, -4), "shoulderR": Vector3(-28, 10, 4), "elbowL": Vector3(-16, 0, 4), "elbowR": Vector3(-16, 0, -4), "handL": Vector3(10, 0, 4), "handR": Vector3(10, 0, -4)}},
							{"t": 0.80, "bones": {"spine": Vector3(-4, -4, 0.8), "chest": Vector3(-6, -6, 0.8), "neck": Vector3(-2.5, 2, -1), "head": Vector3(-5, 4, -2), "shoulderL": Vector3(-22, -8, 2), "shoulderR": Vector3(-24, 8, -2), "elbowL": Vector3(-20, 0, 6), "elbowR": Vector3(-20, 0, -6)}},
							{"t": 1.0,  "bones": {}},
						],
					}
				_:
					return {
						"label": "终局·龙王赌命", "emote": "eye_flash", "color": Color("#ff2a3c"), "voice": "win4",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.24, "bones": {"hips": Vector3(0, -10, 1.0), "thighL": Vector3(0, 5, -1.0), "thighR": Vector3(0, 5, -1.0), "spine": Vector3(3, 4, 0), "chest": Vector3(4, 6, 0), "neck": Vector3(3, 2, 0), "head": Vector3(6, 4, 0), "shoulderR": Vector3(-18, 6, -7), "elbowR": Vector3(-36, 0, -10)}},
							{"t": 0.50, "bones": {"hips": Vector3(2, 14, -1.8), "thighL": Vector3(0, -7, 1.8), "thighR": Vector3(0, -7, 1.8), "spine": Vector3(6, -6, 1), "chest": Vector3(7, -8, 1), "neck": Vector3(-2.5, 3, -1.2), "head": Vector3(-4.5, 6, -2.0), "shoulderR": Vector3(-38, 4, -6), "elbowR": Vector3(-12, 0, -4), "handR": Vector3(-8, 0, -4), "shoulderL": Vector3(6, -3, 11), "elbowL": Vector3(-16, 0, 5)}},
							{"t": 0.82, "bones": {"hips": Vector3(1, 13, -1.6), "thighL": Vector3(0, -6.5, 1.6), "thighR": Vector3(0, -6.5, 1.6), "spine": Vector3(5, -5, 1), "chest": Vector3(6, -7, 1), "neck": Vector3(-2, 3, -1.2), "head": Vector3(-4, 6, -2.0), "shoulderR": Vector3(-34, 4, -6), "elbowR": Vector3(-16, 0, -4)}},
							{"t": 1.0,  "bones": {}},
						],
					}

		1:
			# 1 刃 — 修罗刺青 (3 套绝招)
			match v:
				0:
					return {
						"label": "墨虎·斩", "emote": "eye_flash", "color": Color("#e0162f"), "voice": "win2",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.22, "bones": {"hips": Vector3(4, -16, 1.5), "thighL": Vector3(0, 8, -1.5), "thighR": Vector3(0, 8, -1.5), "spine": Vector3(8, -6, 0), "chest": Vector3(9, -8, 0), "neck": Vector3(-2, 5, -1.5), "head": Vector3(-4, 9, -2.5), "shoulderR": Vector3(-20, 12, -4), "elbowR": Vector3(-36, 0, -10), "shoulderL": Vector3(-14, -4, 9), "elbowL": Vector3(-28, 0, 8)}},
							{"t": 0.44, "bones": {"hips": Vector3(2, 16, -1.8), "thighL": Vector3(0, -8, 1.8), "thighR": Vector3(0, -8, 1.8), "spine": Vector3(3, 8, 1), "chest": Vector3(3, 11, 1), "neck": Vector3(-1.5, -5, 1.2), "head": Vector3(-3, -9, 2.0), "shoulderR": Vector3(-36, -10, -4), "elbowR": Vector3(-12, 0, -4), "handR": Vector3(12, 0, -4), "shoulderL": Vector3(8, -4, 10), "elbowL": Vector3(-18, 0, 5)}},
							{"t": 0.80, "bones": {"hips": Vector3(1, 14, -1.5), "thighL": Vector3(0, -7, 1.5), "thighR": Vector3(0, -7, 1.5), "spine": Vector3(2, 6, 0.8), "chest": Vector3(2, 9, 0.8), "neck": Vector3(-1.5, -4, 1.0), "head": Vector3(-3, -8, 1.8), "shoulderR": Vector3(-30, -8, -5), "elbowR": Vector3(-16, 0, -5)}},
							{"t": 1.0,  "bones": {}},
						],
					}
				1:
					return {
						"label": "刺青百鬼行", "emote": "eye_flash", "color": Color("#6a84ff"), "voice": "win3",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.25, "bones": {"spine": Vector3(6, 0, 0), "chest": Vector3(7, 0, 0), "neck": Vector3(4, 0, 0), "head": Vector3(7, 0, 0), "shoulderL": Vector3(-14, -6, 8), "shoulderR": Vector3(-14, 6, -8), "elbowL": Vector3(-30, 0, 10), "elbowR": Vector3(-30, 0, -10)}},
							{"t": 0.52, "bones": {"spine": Vector3(-4, -5, 0.8), "chest": Vector3(-6, -7, 0.8), "neck": Vector3(-3, 2.5, -1.5), "head": Vector3(-5.5, 4.5, -2.5), "shoulderL": Vector3(-24, -10, -2), "shoulderR": Vector3(-24, 10, 2), "elbowL": Vector3(-14, 0, 4), "elbowR": Vector3(-14, 0, -4), "handL": Vector3(8, 0, 4), "handR": Vector3(8, 0, -4)}},
							{"t": 0.82, "bones": {"spine": Vector3(-3, -4, 0.6), "chest": Vector3(-4.5, -6, 0.6), "neck": Vector3(-2.5, 2, -1.5), "head": Vector3(-4.5, 4, -2.5), "shoulderL": Vector3(-20, -8, 2), "shoulderR": Vector3(-20, 8, -2), "elbowL": Vector3(-18, 0, 5), "elbowR": Vector3(-18, 0, -5)}},
							{"t": 1.0,  "bones": {}},
						],
					}
				_:
					return {
						"label": "终局·修罗断", "emote": "eye_flash", "color": Color("#ff1e38"), "voice": "win4",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.18, "bones": {"hips": Vector3(3, 14, -1.5), "thighL": Vector3(0, -7, 1.5), "thighR": Vector3(0, -7, 1.5), "spine": Vector3(5, 6, 0), "chest": Vector3(6, 9, 0), "shoulderL": Vector3(-30, -8, 4), "elbowL": Vector3(-18, 0, 6), "shoulderR": Vector3(-16, 6, -8), "elbowR": Vector3(-30, 0, -8)}},
							{"t": 0.42, "bones": {"hips": Vector3(3, -15, 1.8), "thighL": Vector3(0, 7.5, -1.8), "thighR": Vector3(0, 7.5, -1.8), "spine": Vector3(4, -7, 0), "chest": Vector3(5, -10, 0), "neck": Vector3(-2, 4, -1.5), "head": Vector3(-4, 8, -2.5), "shoulderR": Vector3(-36, -6, -4), "elbowR": Vector3(-14, 0, -4), "shoulderL": Vector3(6, -3, 10), "elbowL": Vector3(-16, 0, 5)}},
							{"t": 0.78, "bones": {"hips": Vector3(1, -13, 1.4), "thighL": Vector3(0, 6.5, -1.4), "thighR": Vector3(0, 6.5, -1.4), "spine": Vector3(2, -5, 0), "chest": Vector3(2, -7, 0), "neck": Vector3(-1.5, 4, -1.5), "head": Vector3(-3, 7, -2.5), "shoulderR": Vector3(-26, -4, -6), "elbowR": Vector3(-20, 0, -5), "shoulderL": Vector3(-12, -4, 9), "elbowL": Vector3(-24, 0, 6)}},
							{"t": 1.0,  "bones": {}},
						],
					}

		2:
			# 2 蝶姐 — 血蝶夫人 (3 套绝招)
			match v:
				0:
					return {
						"label": "血蝶·乱", "emote": "eye_flash", "color": Color("#ff2a4c"), "voice": "win2",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.22, "bones": {"hips": Vector3(0, -13, 2.8), "thighL": Vector3(0, 6.5, -2.8), "thighR": Vector3(0, 6.5, -2.8), "spine": Vector3(0, 5, -1.5), "chest": Vector3(-2, 7, -1.5), "neck": Vector3(1, -3, 2.2), "head": Vector3(2, -5, 4.0), "shoulderR": Vector3(-30, 8, -5), "elbowR": Vector3(-22, 0, -6), "handR": Vector3(12, 0, -8), "shoulderL": Vector3(-10, -4, 9), "elbowL": Vector3(-16, 0, 5)}},
							{"t": 0.50, "bones": {"hips": Vector3(0, 12, -2.6), "thighL": Vector3(0, -6, 2.6), "thighR": Vector3(0, -6, 2.6), "spine": Vector3(-1, -5, 1.5), "chest": Vector3(-3, -7, 1.5), "neck": Vector3(-1, 3, -2.2), "head": Vector3(-2, 5, -4.0), "shoulderL": Vector3(-30, -8, 5), "elbowL": Vector3(-22, 0, 6), "handL": Vector3(12, 0, 8), "shoulderR": Vector3(-14, 4, -8), "elbowR": Vector3(-24, 0, -6)}},
							{"t": 0.80, "bones": {"hips": Vector3(0, -10, 2.4), "thighL": Vector3(0, 5, -2.4), "thighR": Vector3(0, 5, -2.4), "spine": Vector3(-1, 4, -1.2), "chest": Vector3(-2, 6, -1.2), "neck": Vector3(0.8, -2.5, 2.0), "head": Vector3(1.5, -4.5, 3.8), "shoulderR": Vector3(-24, 6, -6), "elbowR": Vector3(-26, 0, -8), "shoulderL": Vector3(-14, -4, 8), "elbowL": Vector3(-18, 0, 6)}},
							{"t": 1.0,  "bones": {}},
						],
					}
				1:
					return {
						"label": "千蝶葬花", "emote": "eye_flash", "color": Color("#ffcf3a"), "voice": "win3",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.24, "bones": {"hips": Vector3(0, 14, -2.5), "thighL": Vector3(0, -7, 2.5), "thighR": Vector3(0, -7, 2.5), "spine": Vector3(2, -4, 1.2), "chest": Vector3(2, -6, 1.2), "neck": Vector3(1, 3, -1.8), "head": Vector3(2, 6, -3.0), "shoulderR": Vector3(-20, 8, -7), "elbowR": Vector3(-34, 0, -10)}},
							{"t": 0.52, "bones": {"hips": Vector3(0, -12, 2.6), "thighL": Vector3(0, 6, -2.6), "thighR": Vector3(0, 6, -2.6), "spine": Vector3(-4, 5, -1.5), "chest": Vector3(-5, 7, -1.5), "neck": Vector3(-2, -3, 2.0), "head": Vector3(-4, -5, 3.5), "shoulderR": Vector3(-38, 6, -4), "elbowR": Vector3(-18, 0, -6), "handR": Vector3(14, 0, -8), "shoulderL": Vector3(-20, -6, 7), "elbowL": Vector3(-28, 0, 8)}},
							{"t": 0.82, "bones": {"hips": Vector3(0, -11, 2.4), "thighL": Vector3(0, 5.5, -2.4), "thighR": Vector3(0, 5.5, -2.4), "spine": Vector3(-3, 4, -1.3), "chest": Vector3(-4, 6, -1.3), "neck": Vector3(-1, -2.5, 2.2), "head": Vector3(-2, -4.5, 4.0), "shoulderR": Vector3(-30, 6, -5), "elbowR": Vector3(-22, 0, -7)}},
							{"t": 1.0,  "bones": {}},
						],
					}
				_:
					return {
						"label": "终局·彼岸花开", "emote": "eye_flash", "color": Color("#ff1e56"), "voice": "win4",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.24, "bones": {"spine": Vector3(4, 0, 0), "chest": Vector3(5, 0, 0), "neck": Vector3(2.5, 0, 1.5), "head": Vector3(4.5, 0, 2.8), "shoulderL": Vector3(-18, -6, 8), "shoulderR": Vector3(-18, 6, -8), "elbowL": Vector3(-32, 0, 10), "elbowR": Vector3(-32, 0, -10)}},
							{"t": 0.52, "bones": {"spine": Vector3(-6, 0, -1.0), "chest": Vector3(-8, 0, -1.0), "neck": Vector3(-3, 0, 2.5), "head": Vector3(-6, 0, 4.5), "shoulderL": Vector3(-30, -10, 0), "shoulderR": Vector3(-30, 10, 0), "elbowL": Vector3(-14, 0, 5), "elbowR": Vector3(-14, 0, -5), "handL": Vector3(14, 0, 8), "handR": Vector3(14, 0, -8)}},
							{"t": 0.82, "bones": {"spine": Vector3(-4.5, -3, -1.0), "chest": Vector3(-6, -4, -1.0), "neck": Vector3(-2, 1.5, 2.2), "head": Vector3(-4, 3, 4.0), "shoulderL": Vector3(-24, -8, 3), "shoulderR": Vector3(-24, 8, -3), "elbowL": Vector3(-18, 0, 6), "elbowR": Vector3(-18, 0, -6)}},
							{"t": 1.0,  "bones": {}},
						],
					}

		3:
			# 3 红玫 — 双枪赌后 (3 套绝招)
			match v:
				0:
					return {
						"label": "玫瑰·连射", "emote": "eye_flash", "color": Color("#ff2a3c"), "voice": "win2",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.20, "bones": {"hips": Vector3(0, 13, -2.5), "thighL": Vector3(0, -6.5, 2.5), "thighR": Vector3(0, -6.5, 2.5), "spine": Vector3(3, -5, 1.2), "chest": Vector3(3, -7, 1.2), "neck": Vector3(-1, 3, -1.5), "head": Vector3(-2, 5, -2.8), "shoulderR": Vector3(-36, 4, -5), "elbowR": Vector3(-14, 0, -4), "handR": Vector3(-8, 0, -4), "shoulderL": Vector3(-12, -4, 9), "elbowL": Vector3(-24, 0, 6)}},
							{"t": 0.42, "bones": {"hips": Vector3(0, -12, 2.5), "thighL": Vector3(0, 6, -2.5), "thighR": Vector3(0, 6, -2.5), "spine": Vector3(2, 5, -1.2), "chest": Vector3(2, 7, -1.2), "neck": Vector3(-1, -3, 1.5), "head": Vector3(-2, -5, 2.8), "shoulderL": Vector3(-36, -4, 5), "elbowL": Vector3(-14, 0, 4), "handL": Vector3(-8, 0, 4), "shoulderR": Vector3(-22, 6, -7), "elbowR": Vector3(-26, 0, -6)}},
							{"t": 0.72, "bones": {"hips": Vector3(0, 10, -2.2), "thighL": Vector3(0, -5, 2.2), "thighR": Vector3(0, -5, 2.2), "spine": Vector3(-2, -4, 1.2), "chest": Vector3(-3, -6, 1.2), "neck": Vector3(-1, 2.5, -2.2), "head": Vector3(-2, 4.5, -4.0), "shoulderR": Vector3(-32, 6, -6), "elbowR": Vector3(-24, 0, -6), "shoulderL": Vector3(-18, -5, 7), "elbowL": Vector3(-20, 0, 5)}},
							{"t": 1.0,  "bones": {}},
						],
					}
				1:
					return {
						"label": "金弹暴雨", "emote": "eye_flash", "color": Color("#ffd34d"), "voice": "win3",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.18, "bones": {"spine": Vector3(5, 0, 0), "chest": Vector3(6, 0, 0), "neck": Vector3(-2, 0, 0), "head": Vector3(-4, 0, 0), "shoulderL": Vector3(-24, -8, 6), "shoulderR": Vector3(-24, 8, -6), "elbowL": Vector3(-30, 0, 8), "elbowR": Vector3(-30, 0, -8)}},
							{"t": 0.42, "bones": {"spine": Vector3(-3, 0, 0), "chest": Vector3(-4, 0, 0), "neck": Vector3(-2, 0, 1.5), "head": Vector3(-4, 0, 2.8), "shoulderL": Vector3(-34, -8, 2), "shoulderR": Vector3(-34, 8, -2), "elbowL": Vector3(-14, 0, 4), "elbowR": Vector3(-14, 0, -4), "handL": Vector3(-10, 0, 4), "handR": Vector3(-10, 0, -4)}},
							{"t": 0.62, "bones": {"spine": Vector3(-5, 0, 0), "chest": Vector3(-7, 0, 0), "neck": Vector3(-3, 0, -1.8), "head": Vector3(-6, 0, -3.2), "shoulderL": Vector3(-30, -10, 1), "shoulderR": Vector3(-30, 10, -1), "elbowL": Vector3(-18, 0, 5), "elbowR": Vector3(-18, 0, -5)}},
							{"t": 0.82, "bones": {"spine": Vector3(-4, -3, 1), "chest": Vector3(-5, -4, 1), "neck": Vector3(-2, 2, -2), "head": Vector3(-4, 3.5, -3.5), "shoulderL": Vector3(-26, -8, 3), "shoulderR": Vector3(-28, 8, -3), "elbowL": Vector3(-20, 0, 5), "elbowR": Vector3(-20, 0, -5)}},
							{"t": 1.0,  "bones": {}},
						],
					}
				_:
					return {
						"label": "终局·血色玫瑰", "emote": "eye_flash", "color": Color("#ff1840"), "voice": "win4",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.22, "bones": {"hips": Vector3(0, -14, 2.4), "thighL": Vector3(0, 7, -2.4), "thighR": Vector3(0, 7, -2.4), "spine": Vector3(2, -4, -1), "chest": Vector3(2, -6, -1), "neck": Vector3(-1, 5, 1.8), "head": Vector3(-2, 9, 3.2), "shoulderR": Vector3(-22, 6, -7), "elbowR": Vector3(-32, 0, -8)}},
							{"t": 0.50, "bones": {"hips": Vector3(0, 14, -2.6), "thighL": Vector3(0, -7, 2.6), "thighR": Vector3(0, -7, 2.6), "spine": Vector3(-3, -5, 1.4), "chest": Vector3(-4, -7, 1.4), "neck": Vector3(-1.5, 4, -2.2), "head": Vector3(-3, 7, -4.0), "shoulderR": Vector3(-38, 6, -4), "elbowR": Vector3(-16, 0, -5), "handR": Vector3(-6, 0, -4), "shoulderL": Vector3(4, -3, 10), "elbowL": Vector3(-16, 0, 5)}},
							{"t": 0.82, "bones": {"hips": Vector3(0, 12, -2.4), "thighL": Vector3(0, -6, 2.4), "thighR": Vector3(0, -6, 2.4), "spine": Vector3(-2, -4, 1.2), "chest": Vector3(-3, -6, 1.2), "neck": Vector3(-1, 3.5, -2.5), "head": Vector3(-2, 6.5, -4.5), "shoulderR": Vector3(-32, 6, -5), "elbowR": Vector3(-26, 0, -8)}},
							{"t": 1.0,  "bones": {}},
						],
					}

		5:
			# 5 白石 — 退勤赌姬 (3 套清楚反差绝招)
			match v:
				0:
					return {
						"label": "微颤·加注", "emote": "spark", "color": Color("#ff4d7d"), "voice": "win2",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.24, "bones": {"hips": Vector3(1, -10, 1.8), "thighL": Vector3(0, 5, -1.8), "thighR": Vector3(0, 5, -1.8), "spine": Vector3(3, 3, -0.8), "chest": Vector3(4, 4, -0.8), "neck": Vector3(1.5, -1.8, 1.5), "head": Vector3(2.5, -3.0, 2.5), "shoulderR": Vector3(-18, 6, -8), "elbowR": Vector3(-32, 0, -9), "handR": Vector3(8, 0, -6)}},
							{"t": 0.54, "bones": {"hips": Vector3(0, 11, -2.0), "thighL": Vector3(0, -5.5, 2.0), "thighR": Vector3(0, -5.5, 2.0), "spine": Vector3(-2, -4, 1.0), "chest": Vector3(-3, -6, 1.0), "neck": Vector3(-1, 2.5, -1.8), "head": Vector3(-2, 4.5, -3.0), "shoulderR": Vector3(-34, 6, -5), "elbowR": Vector3(-16, 0, -5), "handR": Vector3(-4, 0, -4), "shoulderL": Vector3(-12, -5, 8), "elbowL": Vector3(-22, 0, 6)}},
							{"t": 0.82, "bones": {"hips": Vector3(0, 9, -1.8), "thighL": Vector3(0, -4.5, 1.8), "thighR": Vector3(0, -4.5, 1.8), "spine": Vector3(-1, -3, 0.9), "chest": Vector3(-2, -5, 0.9), "neck": Vector3(-0.8, 2.2, -2.0), "head": Vector3(-1.5, 4.0, -3.4), "shoulderR": Vector3(-28, 6, -6), "elbowR": Vector3(-22, 0, -7)}},
							{"t": 1.0,  "bones": {}},
						],
					}
				1:
					return {
						"label": "夜樱·满开", "emote": "star", "color": Color("#ff4d7d"), "voice": "win3",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.22, "bones": {"hips": Vector3(0, 12, -2.0), "thighL": Vector3(0, -6, 2.0), "thighR": Vector3(0, -6, 2.0), "spine": Vector3(2, -4, 1.0), "chest": Vector3(2, -6, 1.0), "neck": Vector3(1, 2, -1.6), "head": Vector3(2, 4, -2.8), "shoulderL": Vector3(-22, -6, 7), "elbowL": Vector3(-34, 0, 9), "shoulderR": Vector3(-18, 6, -7), "elbowR": Vector3(-30, 0, -8)}},
							{"t": 0.50, "bones": {"hips": Vector3(0, -13, 2.4), "thighL": Vector3(0, 6.5, -2.4), "thighR": Vector3(0, 6.5, -2.4), "spine": Vector3(-3, 4.5, -1.2), "chest": Vector3(-4, 6.5, -1.2), "neck": Vector3(-1.5, -2.5, 2.0), "head": Vector3(-2.5, -4.5, 3.6), "shoulderR": Vector3(-36, 8, -4), "elbowR": Vector3(-18, 0, -6), "handR": Vector3(6, 0, -5), "shoulderL": Vector3(-26, -7, 5), "elbowL": Vector3(-20, 0, 6), "handL": Vector3(6, 0, 5)}},
							{"t": 0.80, "bones": {"hips": Vector3(0, -10, 2.0), "thighL": Vector3(0, 5, -2.0), "thighR": Vector3(0, 5, -2.0), "spine": Vector3(-2, 3.5, -1.0), "chest": Vector3(-3, 5.0, -1.0), "neck": Vector3(-1, -2.0, 1.8), "head": Vector3(-2, -3.5, 3.2), "shoulderR": Vector3(-26, 7, -6), "elbowR": Vector3(-28, 0, -8), "shoulderL": Vector3(-16, -5, 8), "elbowL": Vector3(-24, 0, 7)}},
							{"t": 1.0,  "bones": {}},
						],
					}
				_:
					return {
						"label": "终局·午夜终电", "emote": "crown", "color": Color("#8fb4ff"), "voice": "win4",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.25, "bones": {"hips": Vector3(2, -12, 2.2), "thighL": Vector3(0, 6, -2.2), "thighR": Vector3(0, 6, -2.2), "spine": Vector3(4, 4, -1.0), "chest": Vector3(5, 6, -1.0), "neck": Vector3(2, -2, 1.6), "head": Vector3(3.5, -3.5, 2.8), "shoulderR": Vector3(-20, 7, -7), "elbowR": Vector3(-36, 0, -10), "shoulderL": Vector3(-18, -6, 7), "elbowL": Vector3(-32, 0, 9)}},
							{"t": 0.54, "bones": {"hips": Vector3(0, 14, -2.4), "thighL": Vector3(0, -7, 2.4), "thighR": Vector3(0, -7, 2.4), "spine": Vector3(-3, -5, 1.3), "chest": Vector3(-4, -7, 1.3), "neck": Vector3(-1.5, 3, -2.2), "head": Vector3(-2.5, 5.5, -4.0), "shoulderR": Vector3(-40, 7, -4), "elbowR": Vector3(-14, 0, -4), "handR": Vector3(-6, 0, -4), "shoulderL": Vector3(-22, -6, 6), "elbowL": Vector3(-28, 0, 8), "handL": Vector3(8, 0, 6)}},
							{"t": 0.82, "bones": {"hips": Vector3(0, 11, -2.0), "thighL": Vector3(0, -5.5, 2.0), "thighR": Vector3(0, -5.5, 2.0), "spine": Vector3(-2, -4, 1.1), "chest": Vector3(-3, -5.5, 1.1), "neck": Vector3(-1, 2.6, -2.2), "head": Vector3(-2, 4.8, -3.8), "shoulderR": Vector3(-32, 6, -5), "elbowR": Vector3(-22, 0, -7)}},
							{"t": 1.0,  "bones": {}},
						],
					}

		6:
			# 6 浅田美 — 终面女王 (3 套热情奔放 S 系绝招)
			match v:
				0:
					return {
						"label": "红笔·点名", "emote": "eye_flash", "color": Color("#ff3b8d"), "voice": "win2",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.22, "bones": {"hips": Vector3(0, -12, 2.4), "thighL": Vector3(0, 6, -2.4), "thighR": Vector3(0, 6, -2.4), "spine": Vector3(2, 4, -1.2), "chest": Vector3(2, 6, -1.2), "neck": Vector3(-1, -2.5, 2.2), "head": Vector3(-2, -4.5, 4.0), "shoulderR": Vector3(-28, 9, -5), "elbowR": Vector3(-40, 0, -10), "handR": Vector3(12, 0, -6)}},
							{"t": 0.50, "bones": {"hips": Vector3(2, 13, -2.6), "thighL": Vector3(0, -6.5, 2.6), "thighR": Vector3(0, -6.5, 2.6), "spine": Vector3(5, -5, 1.4), "chest": Vector3(6, -7, 1.4), "neck": Vector3(-2.5, 3, -2.0), "head": Vector3(-4.5, 5.5, -3.5), "shoulderR": Vector3(-38, 4, -5), "elbowR": Vector3(-12, 0, -4), "handR": Vector3(-8, 0, -4), "shoulderL": Vector3(-12, -5, 8), "elbowL": Vector3(-22, 0, 6)}},
							{"t": 0.80, "bones": {"hips": Vector3(1, 11, -2.2), "thighL": Vector3(0, -5.5, 2.2), "thighR": Vector3(0, -5.5, 2.2), "spine": Vector3(3, -4, 1.2), "chest": Vector3(4, -6, 1.2), "neck": Vector3(-2, 2.5, -2.2), "head": Vector3(-3.5, 4.8, -3.8), "shoulderR": Vector3(-32, 5, -6), "elbowR": Vector3(-18, 0, -6)}},
							{"t": 1.0,  "bones": {}},
						],
					}
				1:
					return {
						"label": "炽焰·终面", "emote": "eye_flash", "color": Color("#ff9e3d"), "voice": "win3",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.20, "bones": {"spine": Vector3(6, 0, 0), "chest": Vector3(7, 0, 0), "neck": Vector3(-2.5, 0, 1.6), "head": Vector3(-4.5, 0, 2.8), "shoulderL": Vector3(-20, -7, 6), "shoulderR": Vector3(-20, 7, -6), "elbowL": Vector3(-34, 0, 9), "elbowR": Vector3(-34, 0, -9)}},
							{"t": 0.48, "bones": {"hips": Vector3(0, -14, 2.8), "thighL": Vector3(0, 7, -2.8), "thighR": Vector3(0, 7, -2.8), "spine": Vector3(-5, 5, -1.5), "chest": Vector3(-6, 7, -1.5), "neck": Vector3(-2.5, -3, 2.2), "head": Vector3(-5, -5.5, 4.0), "shoulderL": Vector3(-34, -9, 2), "shoulderR": Vector3(-34, 9, -2), "elbowL": Vector3(-14, 0, 5), "elbowR": Vector3(-14, 0, -5), "handL": Vector3(12, 0, 6), "handR": Vector3(12, 0, -6)}},
							{"t": 0.80, "bones": {"hips": Vector3(0, -11, 2.4), "thighL": Vector3(0, 5.5, -2.4), "thighR": Vector3(0, 5.5, -2.4), "spine": Vector3(-3, 4, -1.2), "chest": Vector3(-4, 6, -1.2), "neck": Vector3(-1.8, -2.5, 2.0), "head": Vector3(-3.5, -4.5, 3.6), "shoulderL": Vector3(-24, -7, 4), "shoulderR": Vector3(-26, 7, -4), "elbowL": Vector3(-20, 0, 6), "elbowR": Vector3(-20, 0, -6)}},
							{"t": 1.0,  "bones": {}},
						],
					}
				_:
					return {
						"label": "终局·全员淘汰", "emote": "eye_flash", "color": Color("#e61e6e"), "voice": "win4",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.22, "bones": {"hips": Vector3(2, 14, -2.4), "thighL": Vector3(0, -7, 2.4), "thighR": Vector3(0, -7, 2.4), "spine": Vector3(4, -5, 1.2), "chest": Vector3(5, -7, 1.2), "neck": Vector3(-1.5, 3, -2.0), "head": Vector3(-3, 5.5, -3.5), "shoulderR": Vector3(-26, 8, -6), "elbowR": Vector3(-38, 0, -10), "shoulderL": Vector3(-18, -6, 7), "elbowL": Vector3(-30, 0, 8)}},
							{"t": 0.48, "bones": {"hips": Vector3(0, -15, 2.8), "thighL": Vector3(0, 7.5, -2.8), "thighR": Vector3(0, 7.5, -2.8), "spine": Vector3(-4, 6, -1.5), "chest": Vector3(-5, 9, -1.5), "neck": Vector3(-2.5, -4, 2.4), "head": Vector3(-4.5, -7.5, 4.2), "shoulderR": Vector3(-40, -6, -4), "elbowR": Vector3(-12, 0, -4), "handR": Vector3(14, 0, -6), "shoulderL": Vector3(-28, -8, 4), "elbowL": Vector3(-18, 0, 6), "handL": Vector3(10, 0, 6)}},
							{"t": 0.82, "bones": {"hips": Vector3(0, -12, 2.4), "thighL": Vector3(0, 6, -2.4), "thighR": Vector3(0, 6, -2.4), "spine": Vector3(-3, 5, -1.3), "chest": Vector3(-4, 7, -1.3), "neck": Vector3(-2, -3.2, 2.2), "head": Vector3(-3.8, -6.0, 4.0), "shoulderR": Vector3(-32, -4, -6), "elbowR": Vector3(-20, 0, -6)}},
							{"t": 1.0,  "bones": {}},
						],
					}

		7:
			# 7 银成文 — 静默过客 (3 套克制冷静低噪绝招)
			match v:
				0:
					return {
						"label": "雨夜·结算", "emote": "think", "color": Color("#5fa8c4"), "voice": "win2",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.24, "bones": {"hips": Vector3(0, -8, 1.0), "thighL": Vector3(0, 4, -1.0), "thighR": Vector3(0, 4, -1.0), "spine": Vector3(2, 2.5, -0.5), "chest": Vector3(2, 3.5, -0.5), "neck": Vector3(2.0, -1.5, 0.8), "head": Vector3(3.5, -2.5, 1.2), "shoulderL": Vector3(-18, -5, 7), "elbowL": Vector3(-32, 0, 8)}},
							{"t": 0.54, "bones": {"hips": Vector3(0, 8, -1.0), "thighL": Vector3(0, -4, 1.0), "thighR": Vector3(0, -4, 1.0), "spine": Vector3(2, -3, 0.6), "chest": Vector3(2, -4.5, 0.6), "neck": Vector3(0.5, 2.0, -1.0), "head": Vector3(1.0, 3.5, -1.8), "shoulderR": Vector3(-28, 5, -6), "elbowR": Vector3(-16, 0, -5), "handR": Vector3(-4, 0, -3), "shoulderL": Vector3(4, -2, 10), "elbowL": Vector3(-12, 0, 4)}},
							{"t": 0.82, "bones": {"hips": Vector3(0, 6, -0.8), "thighL": Vector3(0, -3, 0.8), "thighR": Vector3(0, -3, 0.8), "spine": Vector3(1, -2, 0.5), "chest": Vector3(1, -3, 0.5), "neck": Vector3(0.8, 1.5, -0.8), "head": Vector3(1.4, 2.5, -1.4), "shoulderR": Vector3(-20, 4, -7), "elbowR": Vector3(-20, 0, -6)}},
							{"t": 1.0,  "bones": {}},
						],
					}
				1:
					return {
						"label": "静默·零误差", "emote": "eye_flash", "color": Color("#9bd4ea"), "voice": "win3",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.24, "bones": {"hips": Vector3(0, 7, -0.8), "thighL": Vector3(0, -3.5, 0.8), "thighR": Vector3(0, -3.5, 0.8), "spine": Vector3(2.5, -2.5, 0.5), "chest": Vector3(3.0, -3.5, 0.5), "neck": Vector3(1.8, 1.5, -0.8), "head": Vector3(3.0, 2.8, -1.2), "shoulderR": Vector3(-14, 4, -8), "elbowR": Vector3(-24, 0, -6)}},
							{"t": 0.52, "bones": {"hips": Vector3(0, -9, 1.2), "thighL": Vector3(0, 4.5, -1.2), "thighR": Vector3(0, 4.5, -1.2), "spine": Vector3(-1.5, 3.2, -0.6), "chest": Vector3(-2.0, 4.5, -0.6), "neck": Vector3(-0.8, -2.2, 1.0), "head": Vector3(-1.4, -3.8, 1.8), "shoulderR": Vector3(-32, 6, -5), "elbowR": Vector3(-12, 0, -4), "handR": Vector3(-6, 0, -4), "shoulderL": Vector3(-12, -4, 8), "elbowL": Vector3(-20, 0, 6)}},
							{"t": 0.82, "bones": {"hips": Vector3(0, -7, 0.9), "thighL": Vector3(0, 3.5, -0.9), "thighR": Vector3(0, 3.5, -0.9), "spine": Vector3(-1.0, 2.5, -0.5), "chest": Vector3(-1.2, 3.5, -0.5), "neck": Vector3(-0.5, -1.6, 0.8), "head": Vector3(-0.8, -2.8, 1.4), "shoulderR": Vector3(-22, 5, -6), "elbowR": Vector3(-18, 0, -5)}},
							{"t": 1.0,  "bones": {}},
						],
					}
				_:
					return {
						"label": "终局·雨停散场", "emote": "star", "color": Color("#dce7f2"), "voice": "win4",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.25, "bones": {"hips": Vector3(0, -10, 1.2), "thighL": Vector3(0, 5, -1.2), "thighR": Vector3(0, 5, -1.2), "spine": Vector3(2.5, 3.5, -0.6), "chest": Vector3(3.0, 4.8, -0.6), "neck": Vector3(2.2, -2.0, 1.0), "head": Vector3(3.8, -3.5, 1.6), "shoulderL": Vector3(-22, -6, 6), "elbowL": Vector3(-36, 0, 9), "shoulderR": Vector3(-12, 4, -8), "elbowR": Vector3(-22, 0, -6)}},
							{"t": 0.56, "bones": {"hips": Vector3(0, 10, -1.2), "thighL": Vector3(0, -5, 1.2), "thighR": Vector3(0, -5, 1.2), "spine": Vector3(-1.5, -3.5, 0.6), "chest": Vector3(-2.0, -5.0, 0.6), "neck": Vector3(-1.0, 2.4, -1.2), "head": Vector3(-1.8, 4.2, -2.0), "shoulderR": Vector3(-34, 5, -5), "elbowR": Vector3(-14, 0, -4), "handR": Vector3(-5, 0, -3), "shoulderL": Vector3(-10, -4, 9), "elbowL": Vector3(-18, 0, 5)}},
							{"t": 0.84, "bones": {"hips": Vector3(0, 8, -1.0), "thighL": Vector3(0, -4, 1.0), "thighR": Vector3(0, -4, 1.0), "spine": Vector3(-1.0, -2.8, 0.5), "chest": Vector3(-1.2, -4.0, 0.5), "neck": Vector3(-0.6, 1.8, -1.0), "head": Vector3(-1.0, 3.2, -1.6), "shoulderR": Vector3(-24, 4, -6), "elbowR": Vector3(-20, 0, -5)}},
							{"t": 1.0,  "bones": {}},
						],
					}

		4:
			# 4 莉莎 — 千牌荷官 (3 套飞牌与同花顺绝招)
			match v:
				0:
					return {
						"label": "红心·连环飞", "emote": "spark", "color": Color("#ff4d6d"), "voice": "win2",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.20, "bones": {"hips": Vector3(0, -12, 2.2), "thighL": Vector3(0, 6, -2.2), "thighR": Vector3(0, 6, -2.2), "spine": Vector3(2, 4, -1.0), "chest": Vector3(2, 6, -1.0), "neck": Vector3(0.8, -2.5, 1.8), "head": Vector3(1.5, -4.5, 3.2), "shoulderR": Vector3(-26, 10, -5), "elbowR": Vector3(-36, 0, -10), "handR": Vector3(14, 0, -6), "shoulderL": Vector3(-12, -5, 8), "elbowL": Vector3(-22, 0, 6)}},
							{"t": 0.44, "bones": {"hips": Vector3(0, 14, -2.4), "thighL": Vector3(0, -7, 2.4), "thighR": Vector3(0, -7, 2.4), "spine": Vector3(3, -6, 1.2), "chest": Vector3(3, -9, 1.2), "neck": Vector3(-1.2, 3.5, -2.0), "head": Vector3(-2.2, 6.0, -3.5), "shoulderR": Vector3(-38, -8, -4), "elbowR": Vector3(-12, 0, -4), "handR": Vector3(-10, 0, -6), "shoulderL": Vector3(6, -3, 10), "elbowL": Vector3(-16, 0, 5)}},
							{"t": 0.78, "bones": {"hips": Vector3(0, 11, -2.0), "thighL": Vector3(0, -5.5, 2.0), "thighR": Vector3(0, -5.5, 2.0), "spine": Vector3(1.5, -4.5, 1.0), "chest": Vector3(1.5, -6.5, 1.0), "neck": Vector3(-1.0, 3.0, -2.2), "head": Vector3(-1.8, 5.2, -3.8), "shoulderR": Vector3(-30, -4, -6), "elbowR": Vector3(-18, 0, -6)}},
							{"t": 1.0,  "bones": {}},
						],
					}
				1:
					return {
						"label": "千牌龙卷", "emote": "eye_flash", "color": Color("#ffd34d"), "voice": "win3",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.22, "bones": {"hips": Vector3(0, 13, -2.4), "thighL": Vector3(0, -6.5, 2.4), "thighR": Vector3(0, -6.5, 2.4), "spine": Vector3(2, -5, 1.2), "chest": Vector3(2, -7, 1.2), "neck": Vector3(1.0, 2.5, -1.8), "head": Vector3(1.8, 4.5, -3.2), "shoulderL": Vector3(-22, -7, 7), "elbowL": Vector3(-34, 0, 9), "shoulderR": Vector3(-22, 7, -7), "elbowR": Vector3(-34, 0, -9)}},
							{"t": 0.50, "bones": {"hips": Vector3(0, -14, 2.6), "thighL": Vector3(0, 7, -2.6), "thighR": Vector3(0, 7, -2.6), "spine": Vector3(-4, 6, -1.4), "chest": Vector3(-5, 8, -1.4), "neck": Vector3(-2.0, -3.2, 2.2), "head": Vector3(-3.5, -5.8, 4.0), "shoulderL": Vector3(-34, -10, 2), "elbowL": Vector3(-16, 0, 5), "handL": Vector3(10, 0, 6), "shoulderR": Vector3(-36, 10, -2), "elbowR": Vector3(-16, 0, -5), "handR": Vector3(10, 0, -6)}},
							{"t": 0.80, "bones": {"hips": Vector3(0, -11, 2.2), "thighL": Vector3(0, 5.5, -2.2), "thighR": Vector3(0, 5.5, -2.2), "spine": Vector3(-2.5, 4.5, -1.2), "chest": Vector3(-3.5, 6.0, -1.2), "neck": Vector3(-1.4, -2.5, 2.0), "head": Vector3(-2.5, -4.5, 3.6), "shoulderL": Vector3(-26, -8, 4), "elbowL": Vector3(-22, 0, 6), "shoulderR": Vector3(-28, 8, -4), "elbowR": Vector3(-22, 0, -6)}},
							{"t": 1.0,  "bones": {}},
						],
					}
				_:
					return {
						"label": "终局·皇家同花顺", "emote": "crown", "color": Color("#ffd34d"), "voice": "win4",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.24, "bones": {"hips": Vector3(1, -13, 2.4), "thighL": Vector3(0, 6.5, -2.4), "thighR": Vector3(0, 6.5, -2.4), "spine": Vector3(3, 4.5, -1.2), "chest": Vector3(4, 6.5, -1.2), "neck": Vector3(1.5, -2.2, 1.8), "head": Vector3(2.8, -4.0, 3.2), "shoulderR": Vector3(-24, 8, -6), "elbowR": Vector3(-38, 0, -10), "handR": Vector3(12, 0, -6), "shoulderL": Vector3(-18, -6, 7), "elbowL": Vector3(-30, 0, 8)}},
							{"t": 0.52, "bones": {"hips": Vector3(0, 14, -2.6), "thighL": Vector3(0, -7, 2.6), "thighR": Vector3(0, -7, 2.6), "spine": Vector3(-5, -5, 1.4), "chest": Vector3(-6, -7, 1.4), "neck": Vector3(-2.2, 3.2, -2.4), "head": Vector3(-4.0, 5.8, -4.2), "shoulderR": Vector3(-42, 6, -3), "elbowR": Vector3(-14, 0, -4), "handR": Vector3(12, 0, -6), "shoulderL": Vector3(-28, -8, 4), "elbowL": Vector3(-24, 0, 7), "handL": Vector3(8, 0, 5)}},
							{"t": 0.82, "bones": {"hips": Vector3(0, 11, -2.2), "thighL": Vector3(0, -5.5, 2.2), "thighR": Vector3(0, -5.5, 2.2), "spine": Vector3(-3.5, -4, 1.2), "chest": Vector3(-4.5, -5.5, 1.2), "neck": Vector3(-1.8, 2.8, -2.2), "head": Vector3(-3.2, 5.0, -4.0), "shoulderR": Vector3(-34, 6, -4), "elbowR": Vector3(-20, 0, -6)}},
							{"t": 1.0,  "bones": {}},
						],
					}

		_:
			# 99 首席荷官 莉莎 (3 套皇家新葡京主桌发牌/开牌盛宴演出)
			match v:
				0:
					return {
						"label": "皇家开牌", "emote": "spark", "color": Color("#ffcf3a"), "voice": "showdown",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.24, "bones": {"hips": Vector3(0, -10, 2.0), "thighL": Vector3(0, 5, -2.0), "thighR": Vector3(0, 5, -2.0), "spine": Vector3(2, 3.5, -1.0), "chest": Vector3(2, 5.0, -1.0), "neck": Vector3(0.5, -2.0, 1.4), "head": Vector3(1.0, -3.5, 2.5), "shoulderR": Vector3(-20, 7, -7), "elbowR": Vector3(-32, 0, -8)}},
							{"t": 0.52, "bones": {"hips": Vector3(0, 12, -2.0), "thighL": Vector3(0, -6, 2.0), "thighR": Vector3(0, -6, 2.0), "spine": Vector3(-2, -4.5, 1.0), "chest": Vector3(-3, -6.5, 1.0), "neck": Vector3(-1.2, 2.8, -1.8), "head": Vector3(-2.2, 4.8, -3.2), "shoulderR": Vector3(-36, -4, -5), "elbowR": Vector3(-14, 0, -4), "handR": Vector3(10, 0, -5), "shoulderL": Vector3(-14, -5, 8), "elbowL": Vector3(-22, 0, 6)}},
							{"t": 0.82, "bones": {"hips": Vector3(0, 10, -1.8), "thighL": Vector3(0, -5, 1.8), "thighR": Vector3(0, -5, 1.8), "spine": Vector3(-1.5, -3.5, 0.9), "chest": Vector3(-2.0, -5.0, 0.9), "neck": Vector3(-1.0, 2.2, -1.6), "head": Vector3(-1.8, 4.0, -2.8), "shoulderR": Vector3(-28, -2, -6), "elbowR": Vector3(-18, 0, -5)}},
							{"t": 1.0,  "bones": {}},
						],
					}
				1:
					return {
						"label": "流金盛宴", "emote": "star", "color": Color("#ffcf3a"), "voice": "bigpot",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.24, "bones": {"spine": Vector3(3, 0, 0), "chest": Vector3(4, 0, 0), "neck": Vector3(1.5, 0, 1.2), "head": Vector3(2.8, 0, 2.0), "shoulderL": Vector3(-18, -6, 8), "shoulderR": Vector3(-18, 6, -8), "elbowL": Vector3(-30, 0, 9), "elbowR": Vector3(-30, 0, -9)}},
							{"t": 0.54, "bones": {"spine": Vector3(-4, 0, -0.8), "chest": Vector3(-5, 0, -0.8), "neck": Vector3(-2.0, 0, 1.8), "head": Vector3(-3.8, 0, 3.2), "shoulderL": Vector3(-30, -9, 2), "shoulderR": Vector3(-30, 9, -2), "elbowL": Vector3(-16, 0, 5), "elbowR": Vector3(-16, 0, -5), "handL": Vector3(10, 0, 5), "handR": Vector3(10, 0, -5)}},
							{"t": 0.82, "bones": {"spine": Vector3(-3, -2, -0.8), "chest": Vector3(-4, -3, -0.8), "neck": Vector3(-1.5, 1.2, 1.6), "head": Vector3(-2.8, 2.4, 2.8), "shoulderL": Vector3(-22, -7, 4), "shoulderR": Vector3(-22, 7, -4), "elbowL": Vector3(-20, 0, 6), "elbowR": Vector3(-20, 0, -6)}},
							{"t": 1.0,  "bones": {}},
						],
					}
				_:
					return {
						"label": "新葡京之巅", "emote": "crown", "color": Color("#ffd954"), "voice": "win",
						"keys": [
							{"t": 0.0,  "bones": {}},
							{"t": 0.24, "bones": {"hips": Vector3(0, -11, 2.0), "thighL": Vector3(0, 5.5, -2.0), "thighR": Vector3(0, 5.5, -2.0), "spine": Vector3(2, 4, -1.0), "chest": Vector3(3, 5.5, -1.0), "shoulderR": Vector3(-24, 7, -6), "elbowR": Vector3(-34, 0, -9), "shoulderL": Vector3(-16, -5, 8), "elbowL": Vector3(-26, 0, 7)}},
							{"t": 0.54, "bones": {"hips": Vector3(0, 12, -2.2), "thighL": Vector3(0, -6, 2.2), "thighR": Vector3(0, -6, 2.2), "spine": Vector3(-4, -4.5, 1.2), "chest": Vector3(-5, -6.5, 1.2), "neck": Vector3(-2.0, 2.8, -2.0), "head": Vector3(-3.6, 5.0, -3.5), "shoulderR": Vector3(-40, 5, -4), "elbowR": Vector3(-14, 0, -4), "handR": Vector3(12, 0, -6), "shoulderL": Vector3(-26, -7, 5), "elbowL": Vector3(-20, 0, 6)}},
							{"t": 0.84, "bones": {"hips": Vector3(0, 10, -1.8), "thighL": Vector3(0, -5, 1.8), "thighR": Vector3(0, -5, 1.8), "spine": Vector3(-3, -3.5, 1.0), "chest": Vector3(-4, -5.0, 1.0), "neck": Vector3(-1.5, 2.4, -1.8), "head": Vector3(-2.8, 4.2, -3.2), "shoulderR": Vector3(-32, 5, -5), "elbowR": Vector3(-20, 0, -6)}},
							{"t": 1.0,  "bones": {}},
						],
					}


## ──────────────────────────────────────────────────────────────────────────────
## On-Table Chief Dealer (99 莉莎) Bespoke Choreography & Living Fidget Library
## Designed specifically for the table bust/waist-up camera so every gesture,
## expression, glance, and rhythm reads unmistakably and smoothly with zero warp!
## ──────────────────────────────────────────────────────────────────────────────

const DEALER_FIDGET_COUNT := 6


static func get_dealer_action(action_name: String, variant: int = 0) -> Dictionary:
	var v := posmod(variant, 2)
	match action_name:
		"deal":
			# 灵巧连续发牌：睁大灵动绿瞳前倾扫视，右手优雅抬至桌面上方连贯甩牌，左手托牌
			return {
				"label": "发牌", "face": "blush", "emote": "spark", "color": Color("#ffd34d"),
				"duration": 1.55, "rhythm": "deal",
				"keys": [
					{"t": 0.0,  "bones": {}},
					{"t": 0.16, "bones": {"spine": Vector3(5, -7, 1.8), "chest": Vector3(5, -10, 1.8), "neck": Vector3(2, -4, -1.8), "head": Vector3(4, -8, -3.2), "shoulderL": Vector3(-34, -10, 6), "elbowL": Vector3(-48, 0, 12), "handL": Vector3(10, 0, 8), "shoulderR": Vector3(-42, 10, -4), "elbowR": Vector3(-34, 0, -8), "handR": Vector3(-12, 0, -6)}},
					{"t": 0.46, "bones": {"spine": Vector3(6, 4, -1.4), "chest": Vector3(6, 6, -1.4), "neck": Vector3(2.2, 2.5, 1.4), "head": Vector3(4.0, 5.0, 2.6), "shoulderL": Vector3(-34, -10, 6), "elbowL": Vector3(-48, 0, 12), "handL": Vector3(10, 0, 8), "shoulderR": Vector3(-48, -8, -4), "elbowR": Vector3(-18, 0, -5), "handR": Vector3(16, 0, -8)}},
					{"t": 0.74, "bones": {"spine": Vector3(5, 9, -1.8), "chest": Vector3(5, 12, -1.8), "neck": Vector3(2, 5, 2.0), "head": Vector3(3.5, 9, 3.6), "shoulderL": Vector3(-30, -8, 7), "elbowL": Vector3(-44, 0, 10), "shoulderR": Vector3(-44, 6, -5), "elbowR": Vector3(-26, 0, -6), "handR": Vector3(-8, 0, -6)}},
					{"t": 1.0,  "bones": {}},
				],
			}

		"shuffle":
			# 优雅双臂交错洗牌：微低头专注看牌，双手胸前交替叠切，嘴角带笑
			return {
				"label": "洗牌", "face": "focus", "emote": "", "color": Color("#ffcf3a"),
				"duration": 1.75, "rhythm": "shuffle",
				"keys": [
					{"t": 0.0,  "bones": {}},
					{"t": 0.20, "bones": {"spine": Vector3(5, 0, 0), "chest": Vector3(5, 0, 0), "neck": Vector3(3.5, -1.5, 1.2), "head": Vector3(6.5, -2.5, 2.2), "shoulderL": Vector3(-26, -10, 4), "elbowL": Vector3(-38, 0, 12), "handL": Vector3(10, 0, 8), "shoulderR": Vector3(-26, 10, -4), "elbowR": Vector3(-38, 0, -12), "handR": Vector3(10, 0, -8)}},
					{"t": 0.55, "bones": {"spine": Vector3(6, 2, -0.8), "chest": Vector3(6, 3, -0.8), "neck": Vector3(3.0, 2.0, -1.4), "head": Vector3(5.5, 3.5, -2.4), "shoulderL": Vector3(-28, -10, 4), "elbowL": Vector3(-40, 0, 12), "handL": Vector3(12, 0, 8), "shoulderR": Vector3(-28, 10, -4), "elbowR": Vector3(-40, 0, -12), "handR": Vector3(12, 0, -8)}},
					{"t": 0.82, "bones": {"spine": Vector3(4, -2, 0.8), "chest": Vector3(4, -3, 0.8), "neck": Vector3(2.0, -1.0, 1.5), "head": Vector3(3.5, -2.0, 2.6), "shoulderL": Vector3(-24, -8, 6), "elbowL": Vector3(-34, 0, 10), "shoulderR": Vector3(-24, 8, -6), "elbowR": Vector3(-34, 0, -10)}},
					{"t": 1.0,  "bones": {}},
				],
			}

		"reveal":
			# 翻牌/转牌/河牌优雅亮牌：蓄势微转 -> 潇洒舒展拂手亮出公共牌 + 眼神闪光
			if v == 1:
				return {
					"label": "河牌亮牌", "face": "blush", "emote": "star", "color": Color("#ff4d7d"),
					"duration": 1.45, "rhythm": "",
					"keys": [
						{"t": 0.0,  "bones": {}},
						{"t": 0.22, "bones": {"spine": Vector3(4, -8, 1.5), "chest": Vector3(4, -10, 1.5), "neck": Vector3(1.5, 3, -1.5), "head": Vector3(3, 5, -2.8), "shoulderR": Vector3(-32, 10, -5), "elbowR": Vector3(-44, 0, -10), "shoulderL": Vector3(-22, -7, 7), "elbowL": Vector3(-36, 0, 9)}},
						{"t": 0.50, "bones": {"spine": Vector3(-3, 9, -2.0), "chest": Vector3(-4, 12, -2.0), "neck": Vector3(-2, -3.5, 2.5), "head": Vector3(-4, -6.5, 4.5), "shoulderR": Vector3(-48, -10, -4), "elbowR": Vector3(-16, 0, -4), "handR": Vector3(14, 0, -8), "shoulderL": Vector3(-36, -10, 4), "elbowL": Vector3(-24, 0, 6), "handL": Vector3(12, 0, 6)}},
						{"t": 0.80, "bones": {"spine": Vector3(-2, 7, -1.6), "chest": Vector3(-3, 9, -1.6), "neck": Vector3(-1.5, -3, 2.2), "head": Vector3(-3, -5.5, 4.0), "shoulderR": Vector3(-36, -6, -6), "elbowR": Vector3(-22, 0, -5)}},
						{"t": 1.0,  "bones": {}},
					],
				}
			return {
				"label": "翻牌亮出", "face": "blush", "emote": "spark", "color": Color("#ffcf3a"),
				"duration": 1.25, "rhythm": "",
				"keys": [
					{"t": 0.0,  "bones": {}},
					{"t": 0.24, "bones": {"spine": Vector3(3, -6, 1.2), "chest": Vector3(3, -8, 1.2), "neck": Vector3(1.5, 2.5, -1.2), "head": Vector3(2.5, 4.5, -2.2), "shoulderR": Vector3(-30, 10, -5), "elbowR": Vector3(-42, 0, -9)}},
					{"t": 0.54, "bones": {"spine": Vector3(-2, 8, -1.8), "chest": Vector3(-3, 10, -1.8), "neck": Vector3(-1.2, -3.0, 2.4), "head": Vector3(-2.4, -5.2, 4.2), "shoulderR": Vector3(-46, -8, -4), "elbowR": Vector3(-18, 0, -5), "handR": Vector3(14, 0, -7), "shoulderL": Vector3(-20, -6, 8), "elbowL": Vector3(-30, 0, 7)}},
					{"t": 0.82, "bones": {"spine": Vector3(-1, 6, -1.4), "chest": Vector3(-2, 8, -1.4), "neck": Vector3(-1.0, -2.5, 2.0), "head": Vector3(-2.0, -4.5, 3.6), "shoulderR": Vector3(-34, -4, -6), "elbowR": Vector3(-24, 0, -6)}},
					{"t": 1.0,  "bones": {}},
				],
			}

		"announce":
			# 庄重迷人的开牌宣告：挺胸扬首，双手优雅向外展开
			return {
				"label": "开牌宣告", "face": "smile", "emote": "crown", "color": Color("#ffd954"),
				"duration": 1.7, "rhythm": "",
				"keys": [
					{"t": 0.0,  "bones": {}},
					{"t": 0.22, "bones": {"spine": Vector3(3, 0, 0), "chest": Vector3(3, 0, 0), "neck": Vector3(1.5, 0, 1.5), "head": Vector3(3, 0, 2.5), "shoulderL": Vector3(-20, -8, 6), "shoulderR": Vector3(-20, 8, -6), "elbowL": Vector3(-34, 0, 10), "elbowR": Vector3(-34, 0, -10)}},
					{"t": 0.50, "bones": {"spine": Vector3(-4, 0, -1.0), "chest": Vector3(-5, 0, -1.0), "neck": Vector3(-2.5, 0, 2.2), "head": Vector3(-5.0, 0, 4.0), "shoulderL": Vector3(-32, -10, 2), "shoulderR": Vector3(-32, 10, -2), "elbowL": Vector3(-16, 0, 5), "elbowR": Vector3(-16, 0, -5), "handL": Vector3(12, 0, 7), "handR": Vector3(12, 0, -7)}},
					{"t": 0.82, "bones": {"spine": Vector3(-3, -3, -0.8), "chest": Vector3(-4, -4, -0.8), "neck": Vector3(-2.0, 1.8, 2.0), "head": Vector3(-3.8, 3.2, 3.6), "shoulderL": Vector3(-24, -8, 4), "shoulderR": Vector3(-26, 8, -4), "elbowL": Vector3(-20, 0, 6), "elbowR": Vector3(-20, 0, -6)}},
					{"t": 1.0,  "bones": {}},
				],
			}

		"gasp":
			# ALL-IN 惊呼：身体轻震后仰、双手优雅轻抬、小嘴微张、双颊微红、头顶 !!
			return {
				"label": "震惊惊呼", "face": "gasp", "emote": "bang", "color": Color("#ff5a72"),
				"duration": 1.55, "rhythm": "",
				"keys": [
					{"t": 0.0,  "bones": {}},
					{"t": 0.16, "bones": {"spine": Vector3(-5, 0, 0), "chest": Vector3(-7, 0, 0), "neck": Vector3(-3.0, 0, 2.4), "head": Vector3(-5.5, 0, 4.4), "shoulderL": Vector3(-30, -6, 6), "shoulderR": Vector3(-30, 6, -6), "elbowL": Vector3(-42, 0, 8), "elbowR": Vector3(-42, 0, -8), "handL": Vector3(-10, 0, 6), "handR": Vector3(-10, 0, -6)}},
					{"t": 0.48, "bones": {"spine": Vector3(-4.0, 3, -1.2), "chest": Vector3(-5.5, 4, -1.2), "neck": Vector3(-2.2, -2.2, 2.8), "head": Vector3(-4.2, -4.0, 5.0), "shoulderL": Vector3(-28, -5, 7), "shoulderR": Vector3(-30, 5, -7), "elbowL": Vector3(-38, 0, 7), "elbowR": Vector3(-40, 0, -7)}},
					{"t": 0.78, "bones": {"spine": Vector3(-2.0, 2, -0.8), "chest": Vector3(-3.0, 3, -0.8), "neck": Vector3(-1.4, -1.4, 1.8), "head": Vector3(-2.4, -2.5, 3.4), "shoulderL": Vector3(-22, -4, 8), "shoulderR": Vector3(-24, 4, -8), "elbowL": Vector3(-32, 0, 7), "elbowR": Vector3(-32, 0, -7)}},
					{"t": 1.0,  "bones": {}},
				],
			}

		"celebrate":
			# 派奖欢庆：开怀弯弯笑眼 + 优雅轻拍掌欢呼 + 音符与金辉
			return {
				"label": "欢庆鼓掌", "face": "smile", "emote": "music", "color": Color("#ffe278"),
				"duration": 1.75, "rhythm": "celebrate",
				"keys": [
					{"t": 0.0,  "bones": {}},
					{"t": 0.20, "bones": {"spine": Vector3(-3, -4, 1.5), "chest": Vector3(-4, -6, 1.5), "neck": Vector3(-2.0, 2.5, 2.8), "head": Vector3(-3.8, 4.5, 5.2), "shoulderL": Vector3(-32, -8, 6), "shoulderR": Vector3(-32, 8, -6), "elbowL": Vector3(-42, 0, 8), "elbowR": Vector3(-42, 0, -8), "handL": Vector3(10, 0, 6), "handR": Vector3(10, 0, -6)}},
					{"t": 0.52, "bones": {"spine": Vector3(-3.5, 5, -1.8), "chest": Vector3(-4.5, 7, -1.8), "neck": Vector3(-2.2, -2.8, -3.0), "head": Vector3(-4.2, -5.0, -5.4), "shoulderL": Vector3(-34, -8, 5), "shoulderR": Vector3(-34, 8, -5), "elbowL": Vector3(-40, 0, 7), "elbowR": Vector3(-40, 0, -7), "handL": Vector3(12, 0, 6), "handR": Vector3(12, 0, -6)}},
					{"t": 0.80, "bones": {"spine": Vector3(-2, -2, 1.0), "chest": Vector3(-3, -3, 1.0), "neck": Vector3(-1.4, 1.5, 2.2), "head": Vector3(-2.8, 2.8, 4.0), "shoulderL": Vector3(-28, -6, 6), "shoulderR": Vector3(-28, 6, -6), "elbowL": Vector3(-36, 0, 7), "elbowR": Vector3(-36, 0, -7)}},
					{"t": 1.0,  "bones": {}},
				],
			}

		"wink":
			# 俏皮抛媚眼：可爱歪头 + 右手优雅抬至胸侧/脸畔 + 单眼眨眼 + 脸颊微红 + 星光闪耀
			return {
				"label": "俏皮眨眼", "face": "wink", "emote": "spark", "color": Color("#ffcf3a"),
				"duration": 1.5, "rhythm": "",
				"keys": [
					{"t": 0.0,  "bones": {}},
					{"t": 0.24, "bones": {"hips": Vector3(0, -11, 2.8), "thighL": Vector3(0, 5.5, -2.8), "thighR": Vector3(0, 5.5, -2.8), "spine": Vector3(2, 4, -1.5), "chest": Vector3(2, 6, -1.5), "neck": Vector3(1.2, -3.5, 4.2), "head": Vector3(2.2, -6.5, 7.6), "shoulderR": Vector3(-42, 11, -4), "elbowR": Vector3(-56, 0, -14), "handR": Vector3(16, 0, -10), "shoulderL": Vector3(4, -3, 11), "elbowL": Vector3(-18, 0, 6)}},
					{"t": 0.72, "bones": {"hips": Vector3(0, -12, 3.0), "thighL": Vector3(0, 6.0, -3.0), "thighR": Vector3(0, 6.0, -3.0), "spine": Vector3(2.5, 4.5, -1.6), "chest": Vector3(2.5, 6.5, -1.6), "neck": Vector3(1.4, -4.0, 4.6), "head": Vector3(2.6, -7.2, 8.4), "shoulderR": Vector3(-44, 12, -4), "elbowR": Vector3(-58, 0, -14), "handR": Vector3(18, 0, -10)}},
					{"t": 1.0,  "bones": {}},
				],
			}

		"kiss":
			# 优雅飞吻：右手轻贴唇畔再俏皮送出 + 脸红 + 单眼媚眼 + 爱心 ♥
			return {
				"label": "优雅飞吻", "face": "kiss", "emote": "heart", "color": Color("#ff5c8a"),
				"duration": 1.8, "rhythm": "",
				"keys": [
					{"t": 0.0,  "bones": {}},
					{"t": 0.26, "bones": {"spine": Vector3(3, 4, -1.2), "chest": Vector3(3, 5, -1.2), "neck": Vector3(1.2, -2.5, 3.2), "head": Vector3(2.2, -4.5, 5.8), "shoulderR": Vector3(-32, 11, -4), "elbowR": Vector3(-42, 0, -12), "handR": Vector3(16, 0, -8), "shoulderL": Vector3(3, -3, 11), "elbowL": Vector3(-16, 0, 5)}},
					{"t": 0.56, "bones": {"spine": Vector3(5, -5, 1.4), "chest": Vector3(6, -7, 1.4), "neck": Vector3(-1.0, 2.2, -2.4), "head": Vector3(-1.8, 4.0, -4.2), "shoulderR": Vector3(-36, -4, -6), "elbowR": Vector3(-16, 0, -4), "handR": Vector3(-12, 0, -6), "shoulderL": Vector3(-8, -4, 9), "elbowL": Vector3(-20, 0, 6)}},
					{"t": 0.80, "bones": {"spine": Vector3(4, -4, 1.2), "chest": Vector3(4.5, -5, 1.2), "neck": Vector3(-0.8, 1.8, -2.0), "head": Vector3(-1.5, 3.4, -3.6), "shoulderR": Vector3(-30, -2, -6), "elbowR": Vector3(-20, 0, -5), "handR": Vector3(-8, 0, -5)}},
					{"t": 1.0,  "bones": {}},
				],
			}

		"beckon":
			# 轮到玩家行动：微笑微微前倾注视玩家，右手轻柔举至胸前招手示意“请出牌”
			return {
				"label": "请您行动", "face": "blush", "emote": "spark", "color": Color("#ffcf3a"),
				"duration": 1.45, "rhythm": "beckon",
				"keys": [
					{"t": 0.0,  "bones": {}},
					{"t": 0.25, "bones": {"spine": Vector3(5.5, -3, 1.0), "chest": Vector3(6, -4, 1.0), "neck": Vector3(-1.8, 1.5, 2.5), "head": Vector3(-3.2, 2.8, 4.5), "shoulderR": Vector3(-38, 8, -5), "elbowR": Vector3(-44, 0, -10), "handR": Vector3(-12, 0, -6), "shoulderL": Vector3(-10, -4, 9), "elbowL": Vector3(-22, 0, 6)}},
					{"t": 0.68, "bones": {"spine": Vector3(6.0, -3, 1.0), "chest": Vector3(6.5, -4, 1.0), "neck": Vector3(-2.0, 1.8, 3.0), "head": Vector3(-3.6, 3.2, 5.2), "shoulderR": Vector3(-40, 9, -5), "elbowR": Vector3(-48, 0, -11), "handR": Vector3(14, 0, -6)}},
					{"t": 1.0,  "bones": {}},
				],
			}

		"nod":
			# 玩家跟注/过牌时的优雅微笑颔首认可
			return {
				"label": "微笑颔首", "face": "blush", "emote": "", "color": Color("#ffcf3a"),
				"duration": 1.05, "rhythm": "",
				"keys": [
					{"t": 0.0,  "bones": {}},
					{"t": 0.28, "bones": {"spine": Vector3(3.0, 0, 0), "chest": Vector3(3.5, 0, 0), "neck": Vector3(3.5, 0, 1.4), "head": Vector3(6.8, 0, 2.6), "shoulderR": Vector3(-24, 7, -7), "elbowR": Vector3(-34, 0, -8)}},
					{"t": 0.60, "bones": {"spine": Vector3(1.0, 0, 0), "chest": Vector3(1.2, 0, 0), "neck": Vector3(-0.8, 0, 2.0), "head": Vector3(-1.5, 0, 3.6), "shoulderR": Vector3(-20, 6, -8), "elbowR": Vector3(-30, 0, -7)}},
					{"t": 1.0,  "bones": {}},
				],
			}

		"excited":
			# 大加注/大底池时的双眸放光、兴奋前倾
			return {
				"label": "大注惊喜", "face": "blush", "emote": "star", "color": Color("#ffcf3a"),
				"duration": 1.45, "rhythm": "",
				"keys": [
					{"t": 0.0,  "bones": {}},
					{"t": 0.24, "bones": {"spine": Vector3(6.5, 0, 0), "chest": Vector3(7.5, 0, 0), "neck": Vector3(-2.5, 0, 2.2), "head": Vector3(-4.5, 0, 4.0), "shoulderL": Vector3(-22, -7, 6), "shoulderR": Vector3(-22, 7, -6), "elbowL": Vector3(-34, 0, 10), "elbowR": Vector3(-34, 0, -10), "handL": Vector3(10, 0, 6), "handR": Vector3(10, 0, -6)}},
					{"t": 0.65, "bones": {"spine": Vector3(5.5, -4, 1.2), "chest": Vector3(6.5, -5, 1.2), "neck": Vector3(-2.2, 2.0, -2.5), "head": Vector3(-4.0, 3.8, -4.5), "shoulderL": Vector3(-20, -6, 7), "shoulderR": Vector3(-24, 7, -6), "elbowL": Vector3(-30, 0, 9), "elbowR": Vector3(-36, 0, -10)}},
					{"t": 1.0,  "bones": {}},
				],
			}

		"pity":
			# 玩家弃牌或惜败时的轻柔歪头浅叹
			return {
				"label": "轻叹惋惜", "face": "pity", "emote": "drop", "color": Color("#8cb4ff"),
				"duration": 1.35, "rhythm": "",
				"keys": [
					{"t": 0.0,  "bones": {}},
					{"t": 0.30, "bones": {"spine": Vector3(3, 3, -1.2), "chest": Vector3(3.5, 4, -1.2), "neck": Vector3(2.2, -2.0, -3.5), "head": Vector3(4.2, -3.6, -6.5), "shoulderL": Vector3(4, -2, 11), "shoulderR": Vector3(-16, 6, -8), "elbowR": Vector3(-26, 0, -7)}},
					{"t": 0.68, "bones": {"spine": Vector3(3.5, 3, -1.4), "chest": Vector3(4.0, 4, -1.4), "neck": Vector3(2.8, -1.5, -4.0), "head": Vector3(5.2, -2.8, -7.2), "shoulderR": Vector3(-14, 5, -8), "elbowR": Vector3(-24, 0, -7)}},
					{"t": 1.0,  "bones": {}},
				],
			}

		"hurry":
			# 倒计时催促：俏皮歪头轻点手腕/节拍
			return {
				"label": "俏皮催促", "face": "focus", "emote": "think", "color": Color("#ff9a42"),
				"duration": 1.5, "rhythm": "hurry",
				"keys": [
					{"t": 0.0,  "bones": {}},
					{"t": 0.22, "bones": {"spine": Vector3(5, -4, 1.2), "chest": Vector3(5.5, -5, 1.2), "neck": Vector3(0.5, 2.2, 3.8), "head": Vector3(1.0, 4.0, 6.8), "shoulderR": Vector3(-28, 8, -6), "elbowR": Vector3(-36, 0, -9), "handR": Vector3(10, 0, -6), "shoulderL": Vector3(-12, -5, 8), "elbowL": Vector3(-24, 0, 7)}},
					{"t": 0.72, "bones": {"spine": Vector3(5.5, -4, 1.4), "chest": Vector3(6.0, -5, 1.4), "neck": Vector3(0.8, 2.5, 4.2), "head": Vector3(1.4, 4.5, 7.6), "shoulderR": Vector3(-30, 8, -6), "elbowR": Vector3(-38, 0, -9), "handR": Vector3(12, 0, -6)}},
					{"t": 1.0,  "bones": {}},
				],
			}

		_:
			return get_dealer_fidget(variant)


## Returns one of 6 distinct spontaneous living fidget animations for the table dealer!
static func get_dealer_fidget(index: int) -> Dictionary:
	match posmod(index, DEALER_FIDGET_COUNT):
		0:
			# 1. 从容环顾牌桌左右各座位，眼神灵动巡场
			return {
				"label": "环顾牌桌", "face": "normal", "emote": "", "color": Color("#ffcf3a"),
				"duration": 2.6, "rhythm": "",
				"keys": [
					{"t": 0.0,  "bones": {}},
					{"t": 0.28, "bones": {"spine": Vector3(1.5, -5, 1.2), "chest": Vector3(1.5, -7, 1.2), "neck": Vector3(0.8, -5.5, 2.0), "head": Vector3(1.5, -10.5, 3.6), "shoulderR": Vector3(-16, 6, -8), "elbowR": Vector3(-26, 0, -7)}},
					{"t": 0.66, "bones": {"spine": Vector3(1.5, 5.5, -1.2), "chest": Vector3(1.5, 7.5, -1.2), "neck": Vector3(0.5, 5.8, -2.2), "head": Vector3(1.0, 11.0, -4.0), "shoulderL": Vector3(-16, -6, 8), "elbowL": Vector3(-26, 0, 7)}},
					{"t": 1.0,  "bones": {}},
				],
			}
		1:
			# 2. 轻歪头优雅抬手掠过耳畔秀发/耳环，浅红晕微笑
			return {
				"label": "轻掠耳发", "face": "blush", "emote": "spark", "color": Color("#ffcf3a"),
				"duration": 2.35, "rhythm": "",
				"keys": [
					{"t": 0.0,  "bones": {}},
					{"t": 0.28, "bones": {"hips": Vector3(0, -10, 2.4), "thighL": Vector3(0, 5, -2.4), "thighR": Vector3(0, 5, -2.4), "spine": Vector3(1, 3.5, -1.4), "chest": Vector3(1, 5.0, -1.4), "neck": Vector3(1.0, -3.0, 4.0), "head": Vector3(1.8, -5.5, 7.2), "shoulderR": Vector3(-30, 10, -4), "elbowR": Vector3(-42, 0, -11), "handR": Vector3(14, 0, -8)}},
					{"t": 0.64, "bones": {"hips": Vector3(0, -11, 2.6), "thighL": Vector3(0, 5.5, -2.6), "thighR": Vector3(0, 5.5, -2.6), "spine": Vector3(0.5, 4.0, -1.5), "chest": Vector3(0.5, 5.5, -1.5), "neck": Vector3(1.4, -3.5, 4.5), "head": Vector3(2.4, -6.4, 8.2), "shoulderR": Vector3(-32, 11, -4), "elbowR": Vector3(-40, 0, -10), "handR": Vector3(10, 0, -6)}},
					{"t": 1.0,  "bones": {}},
				],
			}
		2:
			# 3. 俏皮望向镜头单眼眨眼放电
			return {
				"label": "放电眨眼", "face": "wink", "emote": "spark", "color": Color("#ffd34d"),
				"duration": 1.95, "rhythm": "",
				"keys": [
					{"t": 0.0,  "bones": {}},
					{"t": 0.28, "bones": {"spine": Vector3(3.0, 3, -1.2), "chest": Vector3(3.5, 4.5, -1.2), "neck": Vector3(-0.8, -2.5, 3.8), "head": Vector3(-1.4, -4.5, 7.0), "shoulderR": Vector3(-24, 8, -6), "elbowR": Vector3(-36, 0, -10), "handR": Vector3(10, 0, -6)}},
					{"t": 0.70, "bones": {"spine": Vector3(3.5, 3.5, -1.4), "chest": Vector3(4.0, 5.0, -1.4), "neck": Vector3(-1.0, -2.8, 4.2), "head": Vector3(-1.8, -5.0, 7.6), "shoulderR": Vector3(-26, 9, -6), "elbowR": Vector3(-38, 0, -10), "handR": Vector3(12, 0, -6)}},
					{"t": 1.0,  "bones": {}},
				],
			}
		3:
			# 4. 优雅闲暇理牌小动作（等待时双手轻整理牌叠）
			return {
				"label": "轻柔理牌", "face": "focus", "emote": "", "color": Color("#ffcf3a"),
				"duration": 2.2, "rhythm": "shuffle",
				"keys": [
					{"t": 0.0,  "bones": {}},
					{"t": 0.25, "bones": {"spine": Vector3(4.5, 0, 0), "chest": Vector3(4.5, 0, 0), "neck": Vector3(3.0, -1.5, 1.2), "head": Vector3(5.5, -2.8, 2.2), "shoulderL": Vector3(-22, -9, 5), "elbowL": Vector3(-36, 0, 11), "handL": Vector3(8, 0, 7), "shoulderR": Vector3(-22, 9, -5), "elbowR": Vector3(-36, 0, -11), "handR": Vector3(8, 0, -7)}},
					{"t": 0.72, "bones": {"spine": Vector3(4.0, 2, -0.8), "chest": Vector3(4.0, 3, -0.8), "neck": Vector3(2.4, 2.0, -1.5), "head": Vector3(4.5, 3.6, -2.6), "shoulderL": Vector3(-24, -9, 5), "elbowL": Vector3(-38, 0, 11), "shoulderR": Vector3(-24, 9, -5), "elbowR": Vector3(-38, 0, -11)}},
					{"t": 1.0,  "bones": {}},
				],
			}
		4:
			# 5. 舒展肩颈、轻柔摇曳换重心、微笑哼歌
			return {
				"label": "舒展摇曳", "face": "smile", "emote": "music", "color": Color("#ffe278"),
				"duration": 2.5, "rhythm": "",
				"keys": [
					{"t": 0.0,  "bones": {}},
					{"t": 0.30, "bones": {"hips": Vector3(0, 10, -2.6), "thighL": Vector3(0, -5, 2.6), "thighR": Vector3(0, -5, 2.6), "spine": Vector3(-3.0, -4, 1.8), "chest": Vector3(-4.0, -5.5, 1.8), "neck": Vector3(-1.8, 2.5, -3.2), "head": Vector3(-3.2, 4.5, -5.8), "shoulderL": Vector3(-14, -5, 9), "shoulderR": Vector3(-18, 6, -8), "elbowL": Vector3(-22, 0, 6), "elbowR": Vector3(-28, 0, -8)}},
					{"t": 0.68, "bones": {"hips": Vector3(0, -10, 2.6), "thighL": Vector3(0, 5, -2.6), "thighR": Vector3(0, 5, -2.6), "spine": Vector3(-2.0, 4, -1.8), "chest": Vector3(-3.0, 5.5, -1.8), "neck": Vector3(-1.4, -2.5, 3.4), "head": Vector3(-2.6, -4.5, 6.2), "shoulderL": Vector3(-20, -6, 8), "shoulderR": Vector3(-14, 5, -9), "elbowL": Vector3(-30, 0, 8), "elbowR": Vector3(-22, 0, -6)}},
					{"t": 1.0,  "bones": {}},
				],
			}
		_:
			# 6. 托腮好奇打量牌桌，灵动歪头微笑
			return {
				"label": "托腮打量", "face": "blush", "emote": "think", "color": Color("#ffcf3a"),
				"duration": 2.4, "rhythm": "",
				"keys": [
					{"t": 0.0,  "bones": {}},
					{"t": 0.28, "bones": {"spine": Vector3(3.5, -3, 1.2), "chest": Vector3(4.0, -4.5, 1.2), "neck": Vector3(1.5, 2.5, -3.4), "head": Vector3(2.8, 4.8, -6.2), "shoulderR": Vector3(-30, 10, -5), "elbowR": Vector3(-42, 0, -12), "handR": Vector3(12, 0, -7), "shoulderL": Vector3(-10, -4, 9), "elbowL": Vector3(-22, 0, 6)}},
					{"t": 0.68, "bones": {"spine": Vector3(3.5, -2, 1.0), "chest": Vector3(4.0, -3.0, 1.0), "neck": Vector3(1.2, -2.2, 3.0), "head": Vector3(2.2, -4.2, 5.5), "shoulderR": Vector3(-28, 9, -5), "elbowR": Vector3(-40, 0, -11), "handR": Vector3(10, 0, -7)}},
					{"t": 1.0,  "bones": {}},
				],
			}
