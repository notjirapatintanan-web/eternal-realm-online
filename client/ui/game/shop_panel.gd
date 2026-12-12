class_name ShopPanel
extends VBoxContainer
## NPC shop: buy list from data/content/shops.json, sell list from the player's
## inventory. Every button only SENDS an intent (shop_buy / shop_sell); prices,
## gold and inventory are decided by WorldSim (the server in Phase 03).

var sim: WorldSim
var send: Callable                 ## func(cmd: String, args: Array) -> Dictionary
var tooltip_builder: Callable
var npc_entity := -1
var shop_id := ""
var _gold: Label
var _buy_rows: VBoxContainer
var _sell_rows: VBoxContainer
var _confirm: ConfirmationDialog
var _pending_sell := Vector2i(-1, 0)   ## (slot, qty) waiting for confirmation


func _init() -> void:
	add_theme_constant_override("separation", 6)
	_gold = Label.new()
	_gold.add_theme_color_override("font_color", ErTheme.GOLD_BRIGHT)
	add_child(_gold)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 14)
	add_child(cols)
	for spec: Array in [["SHOP_BUY", "_buy_rows"], ["SHOP_SELL", "_sell_rows"]]:
		var v := VBoxContainer.new()
		v.custom_minimum_size = Vector2(400, 0)
		cols.add_child(v)
		v.add_child(ErTheme.header(tr(str(spec[0])), 14))
		var sc := ScrollContainer.new()
		sc.custom_minimum_size = Vector2(400, 300)
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		v.add_child(sc)
		var rows := VBoxContainer.new()
		rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(rows)
		set(str(spec[1]), rows)
	var hint := Label.new()
	hint.text = tr("SHOP_HINT")
	hint.add_theme_font_size_override("font_size", 11)
	hint.add_theme_color_override("font_color", Color(ErTheme.STEEL, 0.8))
	add_child(hint)
	_confirm = ConfirmationDialog.new()
	_confirm.confirmed.connect(func() -> void:
		if _pending_sell.x >= 0:
			send.call("shop_sell", [npc_entity, _pending_sell.x, _pending_sell.y])
		_pending_sell = Vector2i(-1, 0))
	add_child(_confirm)


func open(p_sim: WorldSim, p_send: Callable, p_tooltip: Callable, entity_id: int, npc_id: String) -> void:
	sim = p_sim
	send = p_send
	tooltip_builder = p_tooltip
	npc_entity = entity_id
	shop_id = str(sim.db.npcs.get(npc_id, {}).get("shop", ""))
	refresh()


func shop_name() -> String:
	return ContentDB.text(sim.db.shops.get(shop_id, {}).get("name", shop_id))


func refresh() -> void:
	if sim == null:
		return
	_gold.text = "%s: %d" % [tr("GOLD"), int(sim.character.gold)]
	for c in _buy_rows.get_children():
		c.queue_free()
	for c in _sell_rows.get_children():
		c.queue_free()
	for e in sim.db.shops.get(shop_id, {}).get("stock", []):
		var iid := str(e.item)
		var price := int(e.price)
		var row := _row({"id": iid, "qty": 1, "rarity": "common"}, "%d G" % price)
		var qty := SpinBox.new()
		qty.min_value = 1
		qty.max_value = float(mini(int(sim.db.b("economy", "max_trade_qty", 99)), maxi(1, sim.db.stack_limit(iid))))
		qty.value = 1
		qty.custom_minimum_size = Vector2(70, 0)
		row.add_child(qty)
		var b := Button.new()
		b.text = tr("BTN_BUY")
		b.disabled = int(sim.character.gold) < price
		if b.disabled:
			b.tooltip_text = tr("ERR_NOT_ENOUGH_GOLD")
		b.pressed.connect(func() -> void: send.call("shop_buy", [npc_entity, iid, int(qty.value)]))
		row.add_child(b)
		_buy_rows.add_child(row)
	var any_sell := false
	for i in sim.inventory.capacity():
		var it := sim.inventory.get_slot(i)
		if it.is_empty():
			continue
		var unit := sim.db.sell_price(it)
		if unit <= 0:
			continue
		any_sell = true
		var row := _row(it, "%d G" % unit)
		var slot := i
		var one := Button.new()
		one.text = tr("BTN_SELL")
		one.pressed.connect(func() -> void: _sell(slot, 1))
		row.add_child(one)
		if int(it.qty) > 1:
			var all := Button.new()
			all.text = tr("BTN_SELL_ALL")
			all.pressed.connect(func() -> void: _sell(slot, int(sim.inventory.get_slot(slot).get("qty", 0))))
			row.add_child(all)
		_sell_rows.add_child(row)
	if not any_sell:
		var l := Label.new()
		l.text = tr("SHOP_NOTHING_TO_SELL")
		l.add_theme_color_override("font_color", Color(ErTheme.STEEL, 0.8))
		_sell_rows.add_child(l)


func _row(it: Dictionary, price_text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var slot := ItemSlot.new()
	slot.area = "shop"
	slot.custom_minimum_size = Vector2(40, 40)
	slot.tooltip_builder = tooltip_builder
	slot.set_item(it)
	row.add_child(slot)
	var name_l := Label.new()
	var nm := ContentDB.text(sim.db.item(str(it.id)).get("name", it.id))
	name_l.text = nm if int(it.get("qty", 1)) <= 1 else "%s x%d" % [nm, int(it.qty)]
	name_l.add_theme_color_override("font_color", ErTheme.rarity_color(str(it.get("rarity", "common"))))
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_l.tooltip_text = nm
	name_l.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(name_l)
	var p := Label.new()
	p.text = price_text
	p.add_theme_color_override("font_color", ErTheme.GOLD)
	row.add_child(p)
	return row


## Selling a rare-or-better item asks first (master prompt section 21).
func _sell(slot: int, qty: int) -> void:
	var it := sim.inventory.get_slot(slot)
	if it.is_empty() or qty < 1:
		return
	var order: Array = sim.db.balance.rarity.order
	var from := order.find(str(sim.db.b("rarity", "confirm_from", "rare")))
	if order.find(str(it.get("rarity", "common"))) >= from:
		_pending_sell = Vector2i(slot, qty)
		_confirm.dialog_text = tr("CONFIRM_SELL") % [ContentDB.text(sim.db.item(str(it.id)).get("name", it.id)), sim.db.sell_price(it) * qty]
		_confirm.popup_centered()
	else:
		send.call("shop_sell", [npc_entity, slot, qty])
