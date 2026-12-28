--!strict
-- Uploaded image ids for runtime art. An empty id means "not uploaded yet"; src/shared/Art.luau
-- then shows the Studio-only copy if one exists, or nothing. Code never draws a stand-in.
-- Sources: art/manifest.json (generated art and Astra's UI proofs).

local Assets = {
	-- Topping station: gameplay and environment art (Claude, Higgsfield). The counter_topping
	-- tiles are the earlier preparation background, kept for comparison; bg_topping_clean_v2
	-- (below) replaced them (QA-005).
	counter_topping_1 = "rbxassetid://105850371985802",
	counter_topping_2 = "rbxassetid://130737619585739",
	counter_topping_3 = "rbxassetid://110291528763744",
	counter_topping_4 = "rbxassetid://102567501331121",
	bg_order_1 = "rbxassetid://116441805154909",
	bg_order_2 = "rbxassetid://122235780643550",
	bg_order_3 = "rbxassetid://87431958474283",
	bg_order_4 = "rbxassetid://121403115830833",
	bg_bake_1 = "rbxassetid://82545400701497",
	bg_bake_2 = "rbxassetid://102516831793624",
	bg_bake_3 = "rbxassetid://86658731448716",
	bg_bake_4 = "rbxassetid://82970868106959",
	bg_cut_1 = "rbxassetid://96941810897970",
	bg_cut_2 = "rbxassetid://112265532593094",
	bg_cut_3 = "rbxassetid://73842185036961",
	bg_cut_4 = "rbxassetid://120629532085322",
	prop_order_counter = "rbxassetid://138765202295007",
	board_round = "rbxassetid://124267780319901",
	pizza_raw = "rbxassetid://77621266809939",
	tray_pepperoni = "rbxassetid://117405149652956",
	tray_mushroom = "rbxassetid://105885809091140",
	tray_basil = "rbxassetid://108230873916778",
	tray_olive = "rbxassetid://129039618092298",
	tray_pepper = "rbxassetid://122487317800730",
	topping_pepperoni_1 = "rbxassetid://137351333814618",
	topping_pepperoni_2 = "rbxassetid://101499603272931",
	topping_pepperoni_3 = "rbxassetid://125375904797645",
	topping_mushroom_1 = "rbxassetid://85329037619802",
	topping_mushroom_2 = "rbxassetid://91019578771625",
	topping_mushroom_3 = "rbxassetid://104921629646727",
	topping_basil_1 = "rbxassetid://104132444003148",
	topping_basil_2 = "rbxassetid://132430438255092",
	topping_basil_3 = "rbxassetid://84273788064077",
	topping_olive_1 = "rbxassetid://118241233698348",
	topping_olive_2 = "rbxassetid://105507791446697",
	topping_olive_3 = "rbxassetid://90446214172955",
	topping_pepper_1 = "rbxassetid://92032777538620",
	topping_pepper_2 = "rbxassetid://121691973675764",
	topping_pepper_3 = "rbxassetid://127306191661308",
	topping_pepper_red_1 = "rbxassetid://137858382773556",
	topping_pepper_red_2 = "rbxassetid://131442470200973",
	topping_pepper_red_3 = "rbxassetid://83317701894143",
	-- Baked look of each raw drawing above, piece for piece (G7 v2).
	topping_pepperoni_1_baked = "rbxassetid://70894347040218",
	topping_pepperoni_2_baked = "rbxassetid://73689333787459",
	topping_pepperoni_3_baked = "rbxassetid://103261257161162",
	topping_mushroom_1_baked = "rbxassetid://73256190090318",
	topping_mushroom_2_baked = "rbxassetid://80337212091581",
	topping_mushroom_3_baked = "rbxassetid://136382825546581",
	topping_basil_1_baked = "rbxassetid://125875406526625",
	topping_basil_2_baked = "rbxassetid://87185476775572",
	topping_basil_3_baked = "rbxassetid://78674678524003",
	topping_olive_1_baked = "rbxassetid://110428426890561",
	topping_olive_2_baked = "rbxassetid://119479109008121",
	topping_olive_3_baked = "rbxassetid://123290751363838",
	topping_pepper_1_baked = "rbxassetid://76529637914750",
	topping_pepper_2_baked = "rbxassetid://101560703089393",
	topping_pepper_3_baked = "rbxassetid://98066649170226",
	topping_pepper_red_1_baked = "rbxassetid://138255611280669",
	topping_pepper_red_2_baked = "rbxassetid://96955490508772",
	topping_pepper_red_3_baked = "rbxassetid://135477474010550",
	tray_pepper_mixed = "rbxassetid://99222038556437",
	-- Bake and Cut stations: gameplay art (Claude, Higgsfield; visual-pass G6, G8, G9).
	pizza_bake_light = "rbxassetid://130032931357725",
	pizza_bake_regular = "rbxassetid://113300339318595",
	pizza_bake_well = "rbxassetid://129223295945025",
	pizza_bake_burnt = "rbxassetid://99624513174352",
	board_cut = "rbxassetid://110022152558585",
	prop_oven = "rbxassetid://124148390317976",
	prop_oven_needle = "rbxassetid://102643169053798",
	prop_cutter_wheel = "rbxassetid://129647007261424",
	prop_cutter_handle = "rbxassetid://139244006561835",
	fx_oven_glow = "rbxassetid://117084060181969",
	fx_cut_groove = "rbxassetid://121852099381236",
	fx_cut_groove_b = "rbxassetid://132328692773389",
	fx_cut_groove_c = "rbxassetid://88577604876364",
	fx_oven_glass = "rbxassetid://90898132202673",
	chr_marta_happy = "",
	chr_marta_neutral = "",
	chr_marta_impatient = "",
	chr_marta_grumpy = "",
	chr_bo_happy = "",
	chr_bo_neutral = "",
	chr_bo_impatient = "",
	chr_bo_grumpy = "",
	chr_ines_happy = "",
	chr_ines_neutral = "",
	chr_ines_impatient = "",
	chr_ines_grumpy = "",
	-- Interface (Astra, UI V2 complete pack, 2026-10-19).
	fx_select_ring = "rbxassetid://118144973507287",
	icon_bake_extra_well = "rbxassetid://109068803535429",
	icon_bake_light = "rbxassetid://73209880948536",
	icon_bake_regular = "rbxassetid://121680315477451",
	icon_bake_well_done = "rbxassetid://97645537878707",
	icon_coin = "rbxassetid://100817279504730",
	icon_day = "rbxassetid://84448955004136",
	icon_nav_bake_idle = "rbxassetid://113262099913582",
	icon_nav_bake_selected = "rbxassetid://114640656046068",
	icon_nav_cut_idle = "rbxassetid://88191481883731",
	icon_nav_cut_selected = "rbxassetid://123059077852515",
	icon_nav_order_idle = "rbxassetid://87613164021732",
	icon_nav_order_selected = "rbxassetid://104587797480629",
	-- Dough subject (Astra response 6) in place of the tomato.
	icon_nav_topping_idle = "rbxassetid://87487309691466",
	-- Selected Make tab: Astra's icon_nav_make_selected_v2 (r14, 128x128, uploaded byte-exact
	-- from her original, sha256 753e4c53...702c) in place of the earlier white dough, kept below.
	icon_nav_topping_selected = "rbxassetid://124937179099160",
	icon_nav_topping_selected_r6 = "rbxassetid://112384285693498",
	icon_oven_white = "rbxassetid://81918378805088",
	icon_slices_4 = "rbxassetid://90427064086595",
	icon_slices_6 = "rbxassetid://137097938639592",
	icon_slices_8 = "rbxassetid://111393636185257",
	icon_undo = "rbxassetid://78261471309314",
	ui_badge_alert = "rbxassetid://72328643440159",
	ui_badge_info = "rbxassetid://125176631276872",
	-- Astra's handoff of 23 Dec 2026 (uploaded byte-exact with Lawson's OK of that day): the gold
	-- count, with the outline of ui_badge_info. Work waiting, and an oven at Ready or Overdone.
	ui_badge_gold = "rbxassetid://70434233291842",
	ui_button_secondary_disabled = "rbxassetid://105327834078706",
	ui_button_secondary_idle = "rbxassetid://137808224917951",
	ui_button_secondary_pressed = "rbxassetid://123154939620952",
	ui_card_result = "rbxassetid://119342059119853",
	ui_hud_bar = "rbxassetid://83988221440047",
	ui_nav_bar = "rbxassetid://82052741437024",
	ui_nav_divider = "rbxassetid://112394230744192",
	ui_nav_tab_selected = "rbxassetid://131297783221634",
	ui_oven_badge_burnt = "rbxassetid://92404839408634",
	ui_oven_badge_cooking = "rbxassetid://136105238417686",
	ui_oven_badge_idle = "rbxassetid://137748826195686",
	ui_oven_badge_ready = "rbxassetid://85761367519533",
	ui_oven_pill = "rbxassetid://106749683303455",
	ui_panel_summary = "rbxassetid://71530660753865",
	ui_patience_fill_amber = "rbxassetid://117454301163762",
	ui_patience_fill_green = "rbxassetid://106398314775209",
	ui_patience_fill_red = "rbxassetid://70821799007467",
	ui_patience_track = "rbxassetid://87092227192472",
	ui_rail_panel = "rbxassetid://74480611927153",
	ui_ring_fill_burnt = "rbxassetid://93031353879972",
	ui_ring_fill_cooking = "rbxassetid://116438937854594",
	ui_ring_fill_ready = "rbxassetid://75035447328555",
	ui_scrim = "rbxassetid://81442375649859",
	-- Shift summary pieces (Astra, pizzeria-shift-feedback-v1 = astra-response-7), uploaded
	-- 2026-10-27 from byte-exact originals (the signed copies' C2PA chunk removed; sha256 as
	-- in her manifest).
	icon_shift_complete = "rbxassetid://80363246997143",
	icon_xp_star = "rbxassetid://95841601277453",
	ui_xp_track = "rbxassetid://132100199672261",
	ui_xp_fill = "rbxassetid://136312048271102",
	ui_ticket_clip_rail = "rbxassetid://81682398993051",
	ui_ticket_divider = "rbxassetid://77501679237130",
	ui_ticket_tab_idle = "rbxassetid://75739257591420",
	ui_ticket_tab_selected = "rbxassetid://80463041302408",
	ui_timer_fill = "rbxassetid://86980522024378",
	ui_timer_track = "rbxassetid://110311316826751",
	-- The remaining-cheese gauge (Astra r21, 512 x 128 track and registered fill), uploaded
	-- 2026-11-01 from the delivery's originals (sha256 as in her manifest).
	ui_cheese_remaining_track = "rbxassetid://107640196380081",
	ui_cheese_remaining_fill = "rbxassetid://89074563474884",
	ui_tutorial_hand = "rbxassetid://85949058675409",
	ui_tutorial_target_halo = "rbxassetid://131302856190575",
	-- Interface (Astra, UI V2 integration proof 01).
	ui_button_primary_idle = "rbxassetid://120560215781468",
	ui_button_primary_pressed = "rbxassetid://85109296223960",
	ui_button_primary_disabled = "rbxassetid://100032197525521",
	ui_button_primary_highlighted = "rbxassetid://90052051986078",
	ui_hud_pill = "rbxassetid://71601253006901",
	ui_ticket_top = "rbxassetid://93052828453368",
	ui_ticket_mid = "rbxassetid://135334526342166",
	ui_ticket_bottom = "rbxassetid://134541196617635",
	-- Interface proofs (Astra, UI Proof V1), still used where V2 art is pending.
	ui_orderTicket_blank = "rbxassetid://123450503236796",
	ui_tabBar_idle = "rbxassetid://136048753168015",
	ui_ovenRing_idle = "rbxassetid://95813852347994",
	ui_primary_idle = "rbxassetid://88120177823410",
	ui_primary_pressed = "rbxassetid://75346389083382",
	ui_primary_disabled = "rbxassetid://112864128331424",
	ui_primary_highlighted = "rbxassetid://119412398495780",
	ui_patience_happy = "rbxassetid://102186875157149",
	ui_patience_neutral = "rbxassetid://122474786748509",
	ui_patience_impatient = "rbxassetid://84095838030339",
	ui_patience_grumpy = "rbxassetid://131536348161735",
	-- Interface extension (Astra, response 6, 2026-10-20): Overdone state, standby button, hint
	-- chip, dialogue bubble and tail, pressed glove and arrow, action icons, clean Topping surface.
	ui_oven_badge_overdone = "rbxassetid://85347697967002",
	ui_ring_fill_overdone = "rbxassetid://102194194928020",
	ui_button_primary_standby = "rbxassetid://123279775014466",
	-- The waiting skin of an unavailable primary button (handoff of 23 Dec 2026; 896 x 240, the
	-- outline and slice of ui_button_primary_idle). Cocoa label, never dimmed.
	ui_button_primary_waiting = "rbxassetid://119560277551196",
	ui_hint_chip = "rbxassetid://118093426619889",
	ui_speech_bubble = "rbxassetid://102241835390356",
	ui_speech_tail = "rbxassetid://109572663907288",
	ui_tutorial_hand_pressed = "rbxassetid://125934640701576",
	ui_tutorial_arrow = "rbxassetid://97501261652583",
	icon_take_order_white = "rbxassetid://111662746013650",
	icon_serve_white = "rbxassetid://76831607027353",
	bg_topping_clean_v2 = "rbxassetid://72607256484344",
	-- Astra r13 (art/astra-r13), uploaded 2026-10-26: Cut worktop and optional Topping props.
	bg_cut_clean_ivory = "rbxassetid://88281494803877",
	deco_basil_pot = "rbxassetid://129133759821938",
	deco_shaker_pair = "rbxassetid://82029622934688",
	deco_gingham_cloth = "rbxassetid://81389727068805",
	-- Astra r13 Prep kit, uploaded 2026-10-26 byte-exact (sha256 = the kit manifest's): the Make
	-- tab's board, flour, dough and rolling pin.
	surface_prep_board = "rbxassetid://104278477689375",
	tool_flour_crock = "rbxassetid://91804425451106",
	tool_flour_scoop = "rbxassetid://86137927326439",
	fx_flour_dust = "rbxassetid://116675054243626",
	fx_flour_clump = "rbxassetid://121074614630671",
	tool_dough_tub = "rbxassetid://83613747162655",
	food_dough_ball = "rbxassetid://107550522847792",
	food_dough_roll_01 = "rbxassetid://123075374455535",
	food_dough_roll_02 = "rbxassetid://104573045440090",
	food_dough_roll_03 = "rbxassetid://86706561631768",
	food_dough_roll_04 = "rbxassetid://128168621384471",
	food_dough_roll_05 = "rbxassetid://94822809031954",
	food_dough_roll_06 = "rbxassetid://74281857814960",
	tool_rolling_pin = "rbxassetid://87000234822762",
	-- The same kit, uploaded 2026-10-27 byte-exact: the Make tab's sauce and cheese steps.
	tool_sauce_pot = "rbxassetid://117862564891343",
	tool_ladle_loaded = "rbxassetid://123643808874441",
	tool_ladle_empty = "rbxassetid://85718758566468",
	food_sauce_raw = "rbxassetid://99141428549445",
	food_sauce_dollop = "rbxassetid://121541372225849",
	tool_cheese_bowl = "rbxassetid://72993269606607",
	-- AR-76, the bowl by supply (handoff of 23 Dec 2026; 512 x 512, the full bowl's bounds): by
	-- pinches left of 48, 25-36, 13-24, 1-12 and none. The full bowl above is 37-48.
	tool_cheese_bowl_75 = "rbxassetid://109310652175468",
	tool_cheese_bowl_50 = "rbxassetid://101374426956034",
	tool_cheese_bowl_low = "rbxassetid://136018765792460",
	tool_cheese_bowl_empty = "rbxassetid://113171568169270",
	food_cheese_raw = "rbxassetid://83704168156179",
	-- The same kit, uploaded 2026-10-27 byte-exact (manifest sha256): the baked states that carry
	-- the player's own pizza through Bake, Cut and the result (P13 bare crusts, P15, P14).
	food_crust_light = "rbxassetid://135966052112911",
	food_crust_regular = "rbxassetid://118516807780052",
	food_crust_well = "rbxassetid://116244074109839",
	food_crust_burnt = "rbxassetid://130620142435420",
	food_sauce_cooked = "rbxassetid://97657862155105",
	food_cheese_melted = "rbxassetid://74313384211353",
	food_cheese_golden = "rbxassetid://118860189516118",
	food_cheese_burnt = "rbxassetid://135522129771732",
	-- Astra response 14 corrective exports, uploaded 2026-10-27 byte-exact from the delivered ZIP
	-- (sha256 = her manifest; repo copy art/astra-r14). The r13 ids above stay for the A/B
	-- (Config.FoodArt).
	sauce_material_raw_v2 = "rbxassetid://111641343441596",
	sauce_material_cooked_v2 = "rbxassetid://113678180420157",
	sauce_board_spill_v2 = "rbxassetid://96751259776466",
	food_cheese_melted_v2 = "rbxassetid://108326023513776",
	food_cheese_golden_v2 = "rbxassetid://131417289791457",
	food_cheese_burnt_v2 = "rbxassetid://99315935289797",
	-- Lawson's Batch 1 art (ChatGPT, art-batches 30 Nov - 1 Dec 2026), uploaded 2026-12-01 from the
	-- staged originals (sha256 = the batch INVENTORY.md files) after processing only: crop,
	-- alpha cleanup, resize, and for the melted, well and burnt bases a re-registration to their
	-- golden image by fold correlation (scale about 0.98-1.0, shift up to 29 px of 1254). Nothing
	-- repainted. Exports and their measurements: qa-r1/art-integration-2026-12-01.
	-- Finished cheese bases (MakeLayers, Config.FoodArt.batch1): 1024 px over the dough-local
	-- -1..1 square, disc centred, opaque inside; drawn through the base outline (CheeseMap.look).
	cheese_base_even_melted = "rbxassetid://123173014316954",
	cheese_base_even_golden = "rbxassetid://84833253943014",
	cheese_base_even_well = "rbxassetid://83380611536139",
	cheese_base_even_burnt = "rbxassetid://71050250997872",
	cheese_base_patchy_melted = "rbxassetid://123534195046527",
	cheese_base_patchy_golden = "rbxassetid://108479379268785",
	cheese_base_patchy_well = "rbxassetid://137715036809819",
	cheese_base_patchy_burnt = "rbxassetid://134341674651560",
	cheese_base_heavy_melted = "rbxassetid://127330818941384",
	cheese_base_heavy_golden = "rbxassetid://124226223556584",
	cheese_base_heavy_well = "rbxassetid://109571755242308",
	cheese_base_heavy_burnt = "rbxassetid://112531229367855",
	-- Raw pinches (256 px; the pinch reaches 0.95 of the canvas half width, as food_cheese_raw).
	cheese_raw_pinch_1 = "rbxassetid://130542039940067",
	cheese_raw_pinch_2 = "rbxassetid://113149660250741",
	cheese_raw_pinch_3 = "rbxassetid://99024329421714",
	cheese_raw_pinch_4 = "rbxassetid://98408030761859",
	cheese_raw_pinch_5 = "rbxassetid://114502433917310",
	cheese_raw_pinch_6 = "rbxassetid://83200900507109",
	-- Golden pile heaps (256 px; the heap's width is 0.95 of the canvas, heights in Meta.pileStamps).
	cheese_pile_small = "rbxassetid://139080201163326",
	cheese_pile_medium = "rbxassetid://138425340659898",
	cheese_pile_wide = "rbxassetid://101919714301454",
	-- Fresh sauce pours (256 px; the puddle's width is 0.88 of the canvas, as food_sauce_dollop).
	sauce_pour_1 = "rbxassetid://140598996186550",
	sauce_pour_2 = "rbxassetid://83192272253462",
	sauce_pour_3 = "rbxassetid://126289250145746",
	-- Thick sauce material (1024 px over the -1..1 square, opaque), raw and cooked.
	sauce_material_thick_raw = "rbxassetid://84205781585376",
	sauce_material_thick_cooked = "rbxassetid://80177540758909",
	-- PR 4 Studio sync, uploaded 2026-12-01 from the staged originals (sha256 = the batch INVENTORY
	-- files; the two redos from Lawson's own copies). Processing only: crop to the subject, clear
	-- stray specks outside it, resize. Exports and measurements: qa-r1/playtest-2026-12-01/studio.
	-- Make step strip (Batch 1 nodes; prompts-15-30 icons, cheese and roll from the 1 Dec redos), 256 px.
	ui_step_node_current = "rbxassetid://129780276125344",
	ui_step_node_done = "rbxassetid://93396431490787",
	ui_step_node_next = "rbxassetid://119910321602813",
	icon_step_flour = "rbxassetid://93901642238994",
	icon_step_roll = "rbxassetid://133543069351686",
	icon_step_sauce = "rbxassetid://80234310039273",
	icon_step_cheese = "rbxassetid://84986661336906",
	icon_step_toppings = "rbxassetid://127612014781699",
	-- Astra r19 check and confetti atlas (512 px, 4 x 4 cells of 128 px), uploaded byte-exact.
	icon_save_check_mark = "rbxassetid://83772422380374",
	fx_confetti_atlas = "rbxassetid://121278560406415",
	-- Result receipt (prompts-15-30): the panel whole at 1024 x 683, badge 512 px, service icon 256 px.
	ui_result_card_panel = "rbxassetid://118033140752251",
	ui_grade_badge = "rbxassetid://83135084569974",
	icon_service_small = "rbxassetid://140031168279960",
	-- Make backdrop (batch-03-31-45), whole at 1024 x 683, opaque.
	bg_make_station = "rbxassetid://72512311128093",
	-- Batch 7 Cut counter, uploaded 2026-12-02 from Lawson's own copy (sha256 = batch-07 INVENTORY),
	-- whole at 1024 x 683, opaque.
	bg_cut_station = "rbxassetid://98281174490934",
	-- Batch 1 pouring art: the tilted bowl framed as tool_cheese_bowl (512 px, bowl 0.93); the strands
	-- column on a square canvas (512 px, column 0.98 high), as the code shows it in a square box.
	tool_cheese_bowl_tilted = "rbxassetid://102991276834727",
	-- AR-76, the pouring pose by supply (as the upright set).
	tool_cheese_bowl_tilted_75 = "rbxassetid://137107855085013",
	tool_cheese_bowl_tilted_50 = "rbxassetid://98512470637122",
	tool_cheese_bowl_tilted_low = "rbxassetid://121325583984359",
	tool_cheese_bowl_tilted_empty = "rbxassetid://121453203963749",
	fx_cheese_falling_strands = "rbxassetid://90236132213659",
	-- Tab animations (TabFx, 2026-12-03). NOT UPLOADED YET: an empty id shows the declared
	-- stand-in. Smoke: eight frames cut from the delivered fx_smoke_puff_sheet (batch-03-31-45),
	-- 256 px each, the puff's foot at the bottom centre (repo art/ui/nav-fx). The pencil has not
	-- been made (ART-REQUESTS-PENDING AR-51): a live pencil glyph stands in.
	fx_smoke_puff_1 = "",
	fx_smoke_puff_2 = "",
	fx_smoke_puff_3 = "",
	fx_smoke_puff_4 = "",
	fx_smoke_puff_5 = "",
	fx_smoke_puff_6 = "",
	fx_smoke_puff_7 = "",
	fx_smoke_puff_8 = "",
	icon_nav_order_pencil = "",
	-- Uploaded 2026-10-19 with the rest; no earlier entry.
	topping_basil_baked = "rbxassetid://76051026541638",
	topping_mushroom_baked = "rbxassetid://130710605399267",
	topping_olive_baked = "rbxassetid://87651552393192",
	topping_pepper_baked = "rbxassetid://75899040861071",
	topping_pepperoni_baked = "rbxassetid://93061253255306",
	-- Coin shop cards: declared stand-ins (art/ui/shop-standin), uploaded 2026-12-16.
	shop_tip_jar = "rbxassetid://73886904328995",
	shop_waiting_bench = "rbxassetid://131644379950626",
	shop_striped_awning = "rbxassetid://113055620006839",
	-- Astra's packages AR-58 to AR-68 for the build after version 49 (art/ART-MAP.md), cut into
	-- single images (an atlas wider than 1024 px is shrunk on upload) and uploaded 2026-12-19.
	-- AR-59: the broken second oven, on prop_oven's own canvas.
	ar59_oven_broken = "rbxassetid://94549764306648",
	-- AR-62: Pete's handover letter (1024 x 768).
	ar62_pete_letter = "rbxassetid://102291900653152",
	-- AR-66: purchase effects (512 px cells).
	ar66_fx_glint = "rbxassetid://122549595798195",
	ar66_fx_coin_trail = "rbxassetid://108972707374312",
	ar66_fx_dust = "rbxassetid://78685947251030",
	ar66_fx_gleam = "rbxassetid://100521101825656",
	-- AR-63: the star plaque (1024 x 256) and its earned star (174 px).
	ar63_plaque_base = "rbxassetid://111162581064775",
	ar63_plaque_star = "rbxassetid://123375027796277",
	-- AR-58: removable room wear (1024 px cells).
	ar58_wear_mint_peel = "rbxassetid://97409746784699",
	ar58_wear_plaster_stain = "rbxassetid://134804144096615",
	ar58_wear_glass_crack = "rbxassetid://71300242063667",
	ar58_wear_floor_scuff = "rbxassetid://110140997690098",
	-- AR-64 and AR-65: shop pictures for repairs, decor and tools (512 px cells).
	ar64_repair_oven = "rbxassetid://107435691635401",
	ar64_repair_roof = "rbxassetid://72646595106237",
	ar64_repair_counter = "rbxassetid://97763468678539",
	ar64_repair_window = "rbxassetid://133044228446035",
	ar64_repair_paint = "rbxassetid://89235204144184",
	ar64_repair_floor = "rbxassetid://101596194636771",
	ar65_decor_mat = "rbxassetid://108427596611842",
	ar65_decor_plant = "rbxassetid://85187860084245",
	ar65_decor_table = "rbxassetid://137042988594091",
	ar65_tool_ladle = "rbxassetid://135421600638463",
	ar65_tool_cups = "rbxassetid://118287829233374",
	-- AR-67: what levels 4, 5 and 6 unlock.
	ar67_unlock_mushroom_pepperoni = "rbxassetid://126326731437159",
	ar67_unlock_garden = "rbxassetid://109897188099264",
	ar67_unlock_half_half = "rbxassetid://101264117096325",
	-- AR-68: one picture per kind of day (DayCards ids).
	ar68_day_rainy = "rbxassetid://86465357851700",
	ar68_day_friday = "rbxassetid://88962333415772",
	ar68_day_rush = "rbxassetid://104131550939776",
	ar68_day_welldone = "rbxassetid://76722164015401",
	ar68_day_team = "rbxassetid://84493825643514",
	ar68_day_newest = "rbxassetid://73269226093713",
	ar68_day_big = "rbxassetid://126905072521098",
	ar68_day_party = "rbxassetid://74537651037869",
	ar68_day_quiet = "rbxassetid://128843436563829",
	ar68_day_heat = "rbxassetid://104512253848619",
	-- AR-61: the roof leak's four layers. An isolated preview only: nothing in the game shows
	-- them until the roof repair is decided.
	ar61_leak_stain = "rbxassetid://94952936036872",
	ar61_leak_drop = "rbxassetid://93943880181872",
	ar61_leak_bucket = "rbxassetid://85545453603336",
	ar61_leak_ripple = "rbxassetid://115447873008752",
	-- DECLARED STAND-IN for the tip jar model (prop3d_tip_jar.glb, not imported yet): the shop
	-- card's own jar picture (shop_tip_jar) cut from its cream ground, 407 x 342, uploaded
	-- 2026-12-19. OrderRoom shows it on the counter only while the model is missing.
	room_tip_jar_card = "rbxassetid://102121939242498",
	-- The level-up card (Lawson's approved direction, 2026-12-20): Lawson's final pieces of
	-- 21 Dec 2026 (Petes-Pizzeria-Level-Up-UI.zip, AR-69 to AR-73), uploaded byte-exact. They
	-- replace the stand-ins cut from the approved picture, which were never uploaded.
	lvl_panel = "rbxassetid://92894102524373",
	lvl_card = "rbxassetid://133424198488330",
	lvl_banner = "rbxassetid://97347238141752",
	lvl_pill = "rbxassetid://134637062950709",
	lvl_hat = "rbxassetid://108506418904664",
	lvl_burst = "rbxassetid://93429434944471",
	-- Astra's effect pictures (AR-08, AR-10, AR-23; delivered 30 Nov 2026), uploaded byte-exact on
	-- 22 Dec 2026 with Lawson's go-ahead: a light beam, a four-point sparkle, the summary panel's
	-- glowing outline, an eight-frame flour puff and a soft contact shadow.
	fx_ray_beam = "rbxassetid://104505819122205",
	fx_sparkle = "rbxassetid://103349442064427",
	fx_panel_edge_glow_summary = "rbxassetid://82253909639800",
	fx_flour_puff_sheet = "rbxassetid://109717514468118",
	-- Crumbs for an accepted cut (handoff of 23 Dec 2026): one row of eight 128 px cells.
	fx_cut_crumb_puff_sheet = "rbxassetid://88754002328349",
	fx_contact_shadow = "rbxassetid://70865113879430",
	-- The counter restoration's celebration (26 Dec 2026): the approved clean counter rendered in
	-- Blender (2048x614), its polish light on the same canvas, its blurred silhouette (614x255, tinted
	-- for light or shadow); Astra's sponge emblem and patience icon (512) and soap bubble (256).
	rst_hero_counter = "rbxassetid://97128321334055",
	rst_hero_polish = "rbxassetid://136679442592702",
	rst_hero_glow = "rbxassetid://70788513396424",
	rst_emblem_sponge = "rbxassetid://93124133664297",
	rst_icon_patience = "rbxassetid://118471505335221",
	rst_bubble = "rbxassetid://91612491776709",
	-- Tip Jar Acquired (28 Dec 2026): Blender renders of the game's own jar model, art/tip-jar
	-- (tools/tipjar). Uploaded with Lawson's yes the same day.
	tja_jar_front = "rbxassetid://131841518144783",
	tja_jar_back = "rbxassetid://120012395493919",
	tja_jar_dirty = "rbxassetid://79838691154096",
	tja_jar_polish = "rbxassetid://106424350031935",
	tja_jar_glow = "rbxassetid://91930317906993",
	tja_coin_sheet = "rbxassetid://99612213732635",
	tja_emblem_coin = "rbxassetid://135545580525884",
	-- Awning Restored (28 Dec 2026): Blender renders of the approved awning model, art/awning
	-- (tools/awning), and Astra's emblem and leaves (1024x512, cells of 256). Uploaded with
	-- Lawson's yes the same day.
	awn_cloth = "rbxassetid://72827786397889",
	awn_dust = "rbxassetid://121475400371736",
	awn_light = "rbxassetid://114132779418719",
	awn_parts = "rbxassetid://92686973225988",
	awn_emblem = "rbxassetid://107843404146682",
	awn_leaves = "rbxassetid://75398049907281",
	-- Astra's four candy bubbles behind a restored thing's card (1024 px, cells of 512), made
	-- see-through by tools/awning/bubbles.py. The awning and the bench both use them.
	fx_party_bubbles = "rbxassetid://89124494192606",
	-- Bench Restored (28 Dec 2026): Blender renders of the approved bench model, art/bench
	-- (tools/bench), and Astra's emblem and hand brush. Uploaded with Lawson's yes the same day.
	bnc_emblem = "rbxassetid://132161101981789",
	bnc_emblem_old = "rbxassetid://116828338792405",
	bnc_brush = "rbxassetid://89544982473592",
	bnc_hero = "rbxassetid://139444875513205",
	bnc_polish = "rbxassetid://119256603778665",
	bnc_light = "rbxassetid://115812269105721",
	bnc_glow = "rbxassetid://127352624593528",
	bnc_rivet = "rbxassetid://121046030699009",
	bnc_back = "rbxassetid://130872926055046",
	bnc_back_dirty = "rbxassetid://92878801024192",
	bnc_seat_f = "rbxassetid://120806440068978",
	bnc_seat_f_dirty = "rbxassetid://74709845088391",
	bnc_seat_b = "rbxassetid://78181751245596",
	bnc_seat_b_dirty = "rbxassetid://79556072022048",
	bnc_frame_l = "rbxassetid://127619870171960",
	bnc_frame_l_dirty = "rbxassetid://79524170960849",
	bnc_frame_r = "rbxassetid://91986665281676",
	bnc_frame_r_dirty = "rbxassetid://107918846448341",
	-- Pete's letter (28 Dec 2026): Astra's ar62_pete_letter in three pieces, art/ui/intro
	-- (tools/intro/split_letter.py): the bare sheet, the key, the signature. Uploaded with
	-- Lawson's yes the same day.
	int_letter_sheet = "rbxassetid://85089480689053",
	int_key = "rbxassetid://82410368498581",
	int_signature = "rbxassetid://125100983501193",
	-- Its envelope, seal, roll and emblem: Astra's pack of the same day in its moving parts
	-- (tools/intro/envelope.py). Lawson sent them for this, knowing they would be uploaded.
	int_env_back = "rbxassetid://114284754114966",
	int_env_front = "rbxassetid://140230885646702",
	int_env_flap = "rbxassetid://127984284004118",
	int_seal = "rbxassetid://132947354757420",
	int_roll = "rbxassetid://75905541148919",
	int_emblem = "rbxassetid://103823173478740",
}

-- Layout metadata measured from the runtime exports (fractions of the exported image).
Assets.Meta = {
	-- V2 primary button (896x240) and HUD pill (640x152): slice centres from Astra's manifest;
	-- SliceScale is the rendered height over the source height.
	buttonPrimary = { slice = Rect.new(128, 112, 768, 128), height = 240 },
	hudPill = { slice = Rect.new(88, 70, 552, 82), height = 152, inset = 96 },
	-- V2 ticket: three pieces cut from one 840 px wide master; caps 96 px tall, only the
	-- middle stretches.
	ticket = { width = 840, cap = 96, midHeight = 746 },
	-- Remaining-cheese gauge (Astra r21 README): 512 x 128 canvas; the fill shows through a
	-- clip at (37, 36), 438 x 56 when full, its image never resized as the clip shrinks.
	cheeseGauge = { width = 512, height = 128, clipX = 37, clipY = 36, clipW = 438, clipH = 56, capacity = 48 },
	-- Batch 1 pile heaps, measured on the exports: width and height of the heap's alpha as
	-- shares of its square canvas (each heap centred on its canvas).
	pileStamps = {
		small = { width = 0.95, height = 0.9172 },
		medium = { width = 0.95, height = 0.8466 },
		wide = { width = 0.95, height = 0.5369 },
	},
	-- Batch 1 pours: the puddle's width share of its canvas (the same for all three).
	pourShare = 0.88,
	-- UI V2 complete pack: slice centres in delivered pixels (right/bottom exclusive in the
	-- manifest, so Rect.new takes them as is) and the source height SliceScale divides by.
	buttonSecondary = { slice = Rect.new(88, 72, 424, 88), height = 160 },
	navBar = { slice = Rect.new(72, 70, 952, 74), height = 144 },
	navSelected = { slice = Rect.new(72, 70, 440, 74), height = 144 },
	railTab = { slice = Rect.new(40, 40, 472, 104), height = 144 },
	-- The panel's rounded corners run about 53 px in from each edge, past the manifest's 32 px
	-- slice, so the corners are sliced at 64 px: with 32, the curve's tail sat in the stretched
	-- edges and drew as steps on phones (QA-003).
	railPanel = { slice = Rect.new(64, 64, 384, 704), width = 448 },
	hudBar = { slice = Rect.new(32, 32, 992, 96), height = 128 },
	ovenPill = { slice = Rect.new(100, 94, 700, 106), height = 200, inset = 112 },
	-- Patience track and fills share one 512x64 canvas; the fill shows inside x 14-498.
	meter = { slice = Rect.new(40, 28, 472, 36), height = 64, width = 512, fillLeft = 14, fillRight = 498 },
	panel = { slice = Rect.new(40, 40, 800, 560) },
	-- Cream result card (880x400): its corner curves run 48 px in from the sides and 56 px in
	-- from the top and bottom, so the slice margins are 64 px (with 40 the curve's tail sat in
	-- the stretched edges and drew as a step at the lower corners, QA-010a). SliceScale must
	-- stay at or under height / (2 * corner) so both corners fit.
	card = { slice = Rect.new(64, 64, 816, 336), corner = 64 },
	clipRail = { aspect = 768 / 96 },
	-- Order counter front (trimmed 2683x681); its top edge is the first 9% of the image.
	orderCounter = { aspect = 2683 / 681, top = 0.09 },
	-- Oven badge (128 canvas, body 6-122) and ring fills (256 canvas, body 8-248).
	ovenBadge = { body = 116 / 128 },
	ringFill = { body = 240 / 256 },
	-- Tutorial glove: fingertip in its 256 px canvas (the pressed glove shares it), and the
	-- arrow's tip in its own 256 px canvas (it points up).
	tutorialHand = { tip = Vector2.new(0.44336, 0.05078) },
	tutorialArrow = { tip = Vector2.new(0.49609, 0.0625) },
	-- Summary panel (840x600): the manifest's corrected slice, scaled by the smaller axis.
	panelSummary = { slice = Rect.new(80, 80, 760, 520), width = 840, height = 600 },
	-- XP track (1024x128) and fill (1024x104), from Astra's manifest: SliceScale = shown height
	-- over source height; the fill sits in the track's interior (40 px in from each side, 30 px
	-- from top and bottom), as long as the XP asks for and never squeezed (XpBarPlan). `margin` is
	-- the clear edge round the fill's drawn pill.
	xpTrack = { slice = Rect.new(88, 60, 936, 68), height = 128, insetX = 40, insetY = 30 },
	xpFill = { slice = Rect.new(64, 48, 960, 56), width = 1024, height = 104, margin = 8 },
	-- Hint chip (512x128, body 8-504 x 8-120) and the dialogue bubble (512x256, body 8-504 x
	-- 8-248), both scaled by min(width / source width, height / source height). The tail
	-- (128x64) is its own image: it scales with the bubble and overlaps its bottom by 26 px.
	hintChip = { slice = Rect.new(64, 60, 448, 68), width = 512, height = 128 },
	speechBubble = { slice = Rect.new(80, 80, 432, 176), width = 512, height = 256 },
	speechTail = { width = 128, height = 64, overlap = 26 },
	-- V1 button (secondary actions until V2 secondary art arrives): 640x207 export.
	primarySlice = Rect.new(73, 61, 566, 149),
	primaryAspect = 640 / 207,
	-- Patience: live fill safe region inside the 768x216 export.
	patienceFill = { x = 0.290, y = 0.385, w = 0.628, h = 0.283 },
	patienceAspect = 768 / 216,
	-- Oven ring: band centre radius and band width as fractions of the image size.
	ringBandRadius = 0.433,
	ringBandWidth = 0.092,
	ticketAspect = 344 / 512,
	tabBarAspect = 1024 / 130,
	-- Hollow badge sockets baked into the V1 tab bar (centres as fractions of the bar, outer
	-- ring diameter as a fraction of its height), measured from the 1024x130 export.
	tabBarSockets = { x = { 235 / 1024, 480 / 1024, 725 / 1024, 975 / 1024 }, y = 37 / 130, d = 45 / 130 },
	-- Full-screen backgrounds: virtual size and how they are tiled (each tile <= 1024 px).
	backgrounds = {
		counter_topping = { width = 1920, height = 1080, cols = 2, rows = 2 },
		-- One image, centred: the surface is plain, so either axis may crop (QA-005).
		bg_topping_clean_v2 = { width = 1024, height = 576, cols = 1, rows = 1, align = Vector2.new(0.5, 0.5) },
		bg_order = { width = 1920, height = 1080, cols = 2, rows = 2 },
		bg_bake = { width = 1920, height = 1080, cols = 2, rows = 2 },
		bg_cut = { width = 1920, height = 1080, cols = 2, rows = 2 },
		-- Astra r13: one plain image, centred, so either axis may crop.
		bg_cut_clean_ivory = { width = 1024, height = 576, cols = 1, rows = 1, align = Vector2.new(0.5, 0.5) },
		-- Astra Reply 23: Make's own backdrop, one 3:2 image, centred (uploaded at 1024 x 683).
		bg_make_station = { width = 1536, height = 1024, cols = 1, rows = 1, align = Vector2.new(0.5, 0.5) },
		-- Astra Reply 23 / batch 7: Cut's seafoam counter, one 3:2 image, centred (uploaded at 1024 x 683).
		bg_cut_station = { width = 1536, height = 1024, cols = 1, rows = 1, align = Vector2.new(0.5, 0.5) },
	},
	-- Sprite sizes for art whose proportions drive layout.
	trayAspect = 384 / 313,
	-- The board is drawn this much wider than the pizza that sits on it.
	boardOverPizza = 1 / 0.9,
	-- Oven unit v2 (trimmed 1608x1865; v1's layout fractions hold within about 0.5%): the window, gauge dial centre and radius, number
	-- medallion and the empty lower panel as fractions of the oven image.
	oven = {
		aspect = 1612 / 1857,
		window = { x = 0.035, y = 0.237, w = 0.922, h = 0.512 },
		-- Gauge arc centre, measured on v3 (band edges agree within 1 degree at three radii).
		dial = { x = 0.5, y = 0.144, r = 0.117 },
		-- Angles (degrees from straight up) of the v3 arc's band edges: cold start, teal,
		-- green, amber, red, and the needle's stop at the red end.
		gaugeEdges = { -88, -46, -17, 12, 48.5, 88 },
		plate = { x = 0.5, y = 0.205, w = 0.27, h = 0.05 },
		-- Measured on the drawn disc at 1920 x 1080 (the number sat up and left of it before).
		medallion = { x = 0.215, y = 0.16, d = 0.12 },
		panel = { x = 0.05, y = 0.8, w = 0.9, h = 0.17 },
	},
	needle = { aspect = 263 / 895, hub = 0.873 },
	cutBoard = { aspect = 2227 / 1476 },
	cutterHandle = { aspect = 414 / 1061, axle = 0.097 },
	-- The room's stand-in jar card: its picture's shape, and where the jar's glass ends above
	-- the soft shadow painted under it (share of the picture's height from the top).
	roomJarCard = { aspect = 407 / 342, foot = 0.93 },
	-- The level-up card's pieces (the pack's IMPORT.md). slice: in the file's px; scale: file px
	-- per px of the approved picture, so SliceScale = the card's own scale (LevelUpPlan's s) over
	-- it; corner: the piece's corner radius in the picture's px; lip: its lower lip or rim in the
	-- picture's px. The hat and the title marks are square canvases with clear padding: size is
	-- the canvas, painted the share of its height the drawing fills.
	levelPanel = { slice = Rect.new(112, 112, 912, 408), width = 1024, height = 520, scale = 1024 / 1206, corner = 78 },
	levelCard = { slice = Rect.new(100, 100, 620, 428), width = 720, height = 544, scale = 2, corner = 38.5, lip = 8 },
	levelBanner = { slice = Rect.new(84, 72, 428, 108), width = 512, height = 188, scale = 2, corner = 35, lip = 4 },
	levelPill = { slice = Rect.new(56, 44, 264, 60), width = 320, height = 108, scale = 2, corner = 21, lip = 3 },
	levelHat = { aspect = 1, size = 512, painted = 0.92 },
	levelBurst = { aspect = 1, size = 256, painted = 0.95, side = 0.16 },
	-- The effect pictures, measured on the originals. Roblox stores a picture at most 1024 px on
	-- its long side, so the px here are the stored picture's (the originals times two thirds).
	-- fxRay: the light's source is the bottom centre, bright and wide, tapering upward; `painted`
	-- is the share of the width the beam fills. fxSparkle: `painted` share of its square.
	-- fxEdgeGlow: a glowing rounded outline; `line` is how far its line lies inside the picture's
	-- edges, `corner` the line's corner radius. fxPuff: frames left to right, top to bottom, the
	-- ground `ground` of the way down a frame. fxShadow: the ellipse's share of the picture.
	fxRay = { aspect = 1024 / 1536, painted = 0.51 },
	fxSparkle = { painted = 0.65 },
	fxEdgeGlow = { slice = Rect.new(160, 133, 864, 549), line = Vector2.new(109.5, 84), corner = 23.5 },
	fxPuff = { cols = 4, rows = 2, frames = 8, width = 1024, height = 683, ground = 0.84, frame = 0.055 },
	-- The cut's crumbs: its first puff is centred near (64, 77) of its cell.
	fxCrumbs = { cols = 8, rows = 1, frames = 8, width = 1024, height = 128, frame = 0.03, centre = Vector2.new(64, 77) },
	fxShadow = { aspect = 1.5, wide = 0.65, tall = 0.288 },
}

-- The pack's two aliases (asset-manifest.json): same art under a second name.
Assets.Alias = { icon_bake = "icon_bake_regular", icon_cut = "icon_nav_cut_idle" }

function Assets.get(name: string): string?
	local id = (Assets :: any)[Assets.Alias[name] or name]
	if type(id) == "string" and id ~= "" then
		return id
	end
	return nil
end

return Assets
