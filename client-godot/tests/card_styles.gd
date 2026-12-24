extends Node

const Settings := preload("res://scripts/ui/SettingsPages.gd")

func _ready() -> void:
	AppSettings.muted = true
	var sheet := BottomSheet.new()
	add_child(sheet)
	var original_face := AppSettings.card_face
	var original := AppSettings.card_back
	Settings.cards(sheet,sheet.close_sheet.bind(true))
	await get_tree().process_frame
	await get_tree().process_frame
	var grid: GridContainer = sheet.page.body.get_child(1)
	assert(grid.get_child_count() == AppSettings.CARD_BACKS.size() and grid.size.y > 260)
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("/tmp/dp-card-styles.png")
	for button in grid.get_children():
		button.button_pressed = true
		assert(button.button_group.get_pressed_button() == button)
		assert(AppSettings.card_back == original)
	var tabs := sheet.page.body.get_child(0)
	var faces := sheet.page.body.get_child(2)
	tabs.get_child(1).button_pressed = true
	tabs.get_child(1).pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	assert(faces.visible and not grid.visible and faces.get_child_count() == AppSettings.CARD_FACES.size())
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("/tmp/dp-faces.png")
	for button in faces.get_children():
		button.button_pressed = true
		assert(button.button_group.get_pressed_button() == button)
		assert(AppSettings.card_face == original_face)
	var sets := sheet.page.body.get_child(3)
	tabs.get_child(2).button_pressed = true
	tabs.get_child(2).pressed.emit()
	await get_tree().process_frame
	await get_tree().process_frame
	assert(sets.visible and sets.get_child_count() == 3)
	for preset in sets.get_children():
		preset.button_pressed = true
		preset.pressed.emit()
		for list in [grid,faces]:
			var chosen: BaseButton = list.get_child(0).button_group.get_pressed_button()
			assert(chosen.get_meta("style_id") == preset.get_meta("style_id"))
		assert(preset.button_pressed)
	grid.get_child(0).button_pressed = true
	assert(not sets.get_child(-1).button_pressed)
	if "--capture" in OS.get_cmdline_user_args():
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("/tmp/dp-sets.png")
	sheet.page.back.pressed.emit()
	assert(AppSettings.card_face == original_face)
	assert(AppSettings.card_back == original)
	await get_tree().process_frame
	print("Card styles PASS")
	get_tree().quit()
