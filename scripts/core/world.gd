class_name World
extends RefCounted
## Pure simulation of one run: player, enemies, weapons, pickups, levelling.
## No nodes and no rendering. The game view reads this state each frame; tests
## and the balance bot drive it headlessly. Deterministic for a given seed.
##
## Enemies, bullets and gems are stored as parallel packed arrays (struct of
## arrays) and removed with swap-remove, which keeps per-frame cost low on weak
## phones.

const CELL := 64.0

var data: Dictionary
var bal: Dictionary
var rng := RandomNumberGenerator.new()
var director: SpawnDirector
var upgrade_list: Array = []
var upgrade_defs: Dictionary = {}  # id -> def
var enemy_defs: Array = []  # type index -> def
var enemy_idx: Dictionary = {}  # id -> type index
var _tbeh := PackedInt32Array()  # type index -> BEH_*
const BEH_CHASE := 0
const BEH_RANGED := 1
const BEH_DASH := 2
const BEH_BOSS := 3
const BEH_LEECH := 4  # campaign germs (World "New germs"): leaps, clings and drinks
const BEH_SAC := 5  # ... sits, swells and hatches
const BEH_BORER := 6  # ... digs under the floor and bursts up at your feet
const BEH_MIMIC := 7  # ... sits there looking like a pickup, then bites
const BEH_HOARDER := 8  # ... eats your gems and runs from you
const BEHAVIORS := {"chase": BEH_CHASE, "ranged": BEH_RANGED, "dash": BEH_DASH, "boss": BEH_BOSS, "leech": BEH_LEECH, "sac": BEH_SAC,
	"borer": BEH_BORER, "mimic": BEH_MIMIC, "hoarder": BEH_HOARDER}
const TEAM_HIDDEN := 2  # e_team: a germ under the floor or in disguise. It moves, but nothing can aim at it, hit it or touch it
const BORE_UP := 0  # e_phase of a Borer: on the floor, digging in, under it, about to burst up
const BORE_DIG := 1
const BORE_UNDER := 2
const BORE_WARN := 4  # (3 is a clinging Leech)
const MIMIC_SIT := 0  # ... of a Mimic: disguised, showing its teeth, lunging, catching its breath
const MIMIC_WAKE := 1
const MIMIC_BITE := 2
const MIMIC_REST := 4
## Elite affixes (waves.elites.affixes): each elite gets one extra threat.
const AFFIX_NONE := 0
const CELLS_9: Array[int] = [0, 1, 2, 65536, 65537, 65538, 131072, 131073, 131074]  # grid keys of a cell and its 8 neighbours, from the first one
const GROWN_SRC := {"overkill": true, "dash": true, "lysis": true, "lab": true, "ability": true, "power": true}  # damage that keeps up with germ health
const AFFIX_IDS := ["", "charge", "brood", "volley", "magnet", "burst", "blink"]
## Virulence curveballs (crazygamesv3 W6; difficulty.json, GameData.apply_virulence).
const CURVEBALLS := ["fragments", "shielded", "twin", "regrowth", "commander", "resistance", "daughter"]
const CB_FRAG := 1  # e_cb flags: a fragment (no XP, never fragments again)
const CB_SHIELD := 2  # wears a bubble that blocks the next hit
const CB_CMD := 4  # inside a Commander's aura this step
const CB_DAUGHTER := 8  # the Daughter Cell
# Organ traits (campaign stages, balance.trait, World "Organ traits").
const CB_CLOT := 16  # platelet: leaves a clot when popped
const CB_PUFF := 32  # puffer: bursts a moment after it's popped
const CB_WORM := 64  # a segment of a worm: follows the one ahead
const CB_LINK := 128  # one half of a linked pair: a live wire to its partner
var _frame := 0
const SEP_EVERY := 3  # separation: each pass handles 1/SEP_EVERY of the enemies
## Separation passes per second. Time-based, not per rendered frame: at 30
## steps/s (the sims) it's one pass per step as before; at 60/120 fps the
## phone does 2x/4x less separation work per frame for the same crowd.
const SEP_PASSES_PER_S := 30.0
var _sep_acc := 0.0
var _sep_phase := 0

## Set false in headless sims to skip building event dictionaries.
var emit_events := true
var events: Array = []

var time := 0.0
var run_length := 300.0
var state := "playing"  # playing | levelup | chest | defense_won | dead | won
var dish_r := 0.0  # bounded dish radius (Infection or Nucleus); 0 = open field

# --- Player ---
var p_pos := Vector2.ZERO
var p_radius := 18.0
var p_hp := 100.0
var p_max_hp := 100.0
var p_iframes := 0.0
var p_facing := Vector2.RIGHT
var level := 1
var xp := 0.0
var xp_next := 5.0
var kills := 0
var kills_by_type := {}  # enemy id -> kills this run (lifetime stats, achievements)
var pending_levelups := 0
var offers: Array = []
var owned: Dictionary = {}  # upgrade id -> level
var stats: Dictionary = {}  # global stats (passives + meta)
var meta_bonus: Dictionary = {}
var revives_used := 0
var boss_killed := false
var boss_spawn_t := -1.0  # campaign stars: when the (first) boss arrived
var boss_arrive_t := -1.0  # campaign entrance: telegraph left (s); -9 once she has landed
var boss_arrive_at := Vector2.ZERO
var _entrance: Dictionary = {}  # bal.boss_entrance
var _purge_r := -1.0  # campaign victory purge (balance.victory_purge): the death wave's radius, < 0 = none
var _purge_at := Vector2.ZERO
var _purge_wait := 0.0  # seconds before the wave starts
var _land_wave_done := false
var _land_g0 := 0  # gems below this index predate her landing
var _landing_clear := false  # this step's deaths are her landing's: no streak, chests or Surge fill (critic round 3)
var boss_landed_t := -1.0  # when she landed (the auto-Surge and tips wait a beat after)
var boss_kill_t := -1.0  # and when she died
var boss_index := -1  # enemy index of a live boss, for the HUD bar
var death_cause := ""
var elites_killed := 0
var chests_opened := 0
var dashes := 0

# --- Dash ---
var p_move := Vector2.ZERO  # last movement input
var p_vel := Vector2.ZERO  # actual velocity (eases toward the input: player.accel_s / decel_s)
var p_dash_t := 0.0  # time left in the current dash
var devoured := 0  # germs swallowed this run (balance.devour)
var _devour_n := 0  # ... by the current dash
var _devour_heal := 0.0
var _devour_cut := 0.0
var p_dash_cd := 0.0
var p_dash_dir := Vector2.RIGHT
var p_dash_charges := 1
var _dash_hits := {}  # enemy uids Lunge already hit during this dash
var decoy_pos := Vector2.ZERO  # Afterimage decoy (enemies nearby chase it)
var decoy_t := 0.0
var decoy_cd := 0.0  # Afterimage has its own cooldown, separate from the dash

# --- The Lab (data/lab.json; stats come in through meta_bonus) ---
var lab_cfg: Dictionary = {}  # data.lab.tuning
var shield_cd := 0.0  # Biofilm: time until the shield is back (0 = up)
var second_wind_used := false
var slip_t := 0.0  # Slipstream: time left on the post-dash boost
var _slip_hits := {}  # enemy uids the Slipstream wake already hit
var mutated_offer := ""  # Mutation Lab: the offer that gives 2 levels ("" = none)
## crazygamesv3 W9 (overhaul Lab, lab.tuning.mutation_every > 0): every Nth
## level-up is a MUTATION where every card gives 2 levels (is_mutated()).
var mutation_all := false
var _lu_count := 0  # level-ups opened this run (rerolls don't count)
var inflame_t := 0.0  # Inflammation (overhaul Lab): time left of the damage buff after a hit
var inflame_mult := 0.0  # its bonus damage (0.4 = +40%)
var _ram_t := 0.0  # Thick Skin ram (overhaul Lab): time until the next ram tick
var side_offer := ""  # Side Effects: a trade-off card offered beside the level-up cards ("" = none)
var side_taken: Array = []  # Side Effect ids taken this run
var side_bonus := {}  # their summed stats (+power and -drawback), merged like the shop bonus
var _side_rng := RandomNumberGenerator.new()  # own stream: offering them never changes the run's other rolls

# --- Symptoms (balance.symptoms, Virulence 5+): timed dish events ---
var sym_on := false
var sym_state := 0  # 0 none, 1 warning, 2 active
var sym_id := ""
var sym_t := 0.0  # time left in the warning / the event
var sym_next := 0.0  # run time of the next event
var sym_enemy_speed := 1.0
var sym_player_speed := 1.0
var sym_weapon_speed := 1.0
var beam_pos := Vector2.ZERO  # antibiotics: a point on the beam's centre line
var beam_dir := Vector2.RIGHT  # its travel direction
var beam_w := 0.0
var _sym: Dictionary = {}
var _sym_rng := RandomNumberGenerator.new()
var _sym_hit := {}
var _sym_player_hit := false
var _sym_wave := 0
var _kept_offers: Array = []  # offers put aside by "Later", shown again on reopen
var _kept_mutated := ""
var _kept_mutation_all := false  # W9: a MUTATION level-up put off with "Later" stays one
var head_start_weapon := ""
var crits := 0
var lysis_bursts := 0

# --- Virulence curveballs (crazygamesv3 W6): balance.curveballs = {id: config},
# empty below V4 and outside the overhaul (so those runs are byte-identical) ---
var cb: Dictionary = {}
var _cb_frag: Dictionary = {}
var _cb_shield: Dictionary = {}
var _cb_regrow: Dictionary = {}
var _cb_cmd: Dictionary = {}
var _cb_resist: Dictionary = {}
var _cb_daughter: Dictionary = {}
var _cmd_pos := PackedVector2Array()  # Commander elites this step
var resist: Dictionary = {}  # Resistance: weapon id -> share of its damage germs shrug off
var resist_top := ""  # the weapon germs resist most ("" = none yet)
var _resist_t := 0.0
var _resist_prev: Dictionary = {}  # damage_by at the last check
var daughter_spawned := false
var shields_popped := 0

# --- Elite and boss threats (waves.elites.affixes, enemies.json boss) ---
var elite_cfg: Dictionary = {}
var _evo_cap: Dictionary = {}  # weapon -> evo_<weapon> stat when the shop upgrade is maxed
var boss_def: Dictionary = {}
var rush_cfg: Dictionary = {}  # waves.elites.rush (campaign, Today's Strain): every elite dashes at you
var _rush: Dictionary = {}  # elite uid -> {ph, t, dir, left, hit, wind, cfg}
var rush_dodged := 0  # elites run out of breath this run
const RUSH_READY := 0
const RUSH_AIM := 1  # standing still, its lane drawn
const RUSH_GO := 2
const RUSH_TIRED := 3  # you dodged all of them: out of breath, takes more damage
var p_pull := Vector2.ZERO  # pull on the player this step (Magnet elites, Mother Cell)
var boss_phase := 1  # Mother Cell: 1-3 by HP (phase_at)
var boss_slam := 0  # 0 idle, 1 windup (telegraphed spot), 2 leaping
var boss_slam_t := 0.0
var boss_slam_at := Vector2.ZERO  # where the slam will land
var _boss_aim_t := 0.0
var _boss_slam_cd := 0.0
var _boss_spiral_t := 0.0
var _boss_spiral_a := 0.0
# Campaign organs (experimental overhaul round 1): each stage boss's own move
# (boss_def.sig) and each organ's arena hazard (bal.organ). See "Organs".
var _sig_hp0 := 0.0  # your HP when her signature move began
var boss_sig := 0  # 0 idle, 1 windup (telegraphed), 2 acting, 3 staggered (open: boss_fight.stagger_s, x stagger_dmg_mult damage)
var boss_sig_t := 0.0
var boss_sig_at := Vector2.ZERO  # rush: start; blink: where she lands
var boss_sig_dir := Vector2.RIGHT  # rush lane
var _boss_sig_cd := 3.0
var _sig_drop := 0.0
const HZ_SLOW := 0  # mucus / clots: you move slower inside
const HZ_ACID := 1  # acid: hurts everything inside, in ticks
const HZ_BURST := 2  # spore: telegraphed circle, one hit + a ring of shots
const HZ_ZAP := 3  # synapse: telegraphed line, one hit along it
const HZ_MAX := 28
var org: Dictionary = {}  # bal.hazard ({} = no hazards: other modes are unchanged)
var flow := Vector2.ZERO  # Bloodstream current on you (px/s); germs and gems drift a share
var flow_angle := 0.0
var _flow_to := 0.0
var _flow_t := 0.0
var _flow_germ := 0.0
var _devour: Dictionary = {}  # bal.devour: a dash swallows small germs
var _boss_fight: Dictionary = {}  # bal.boss_fight (campaign): spawn budget / elites / hazards while the boss lives
var _base_budget_mult := 1.0
var _flow_gem := 0.0
var _hz_t := 0.0
var _hz_tick := 0.0
var hz_kind := PackedInt32Array()
var hz_a := PackedVector2Array()
var hz_b := PackedVector2Array()  # zap: the far end
var hz_r := PackedFloat32Array()
var hz_warm := PackedFloat32Array()  # telegraph left (s): harmless while > 0
var hz_warm0 := PackedFloat32Array()
var hz_life := PackedFloat32Array()  # life left once live
var hz_life0 := PackedFloat32Array()
var hz_dmg := PackedFloat32Array()
var hz_fx := PackedFloat32Array()  # slow: speed mult; acid/burst/zap: share of a germ's max HP
var p_slow_mult := 1.0  # this step's slow from mucus / clots
var hoarders_lost := 0  # Hoarders that got away this run
var hoarders_caught := 0
var mimics_woken := 0
var leech_n := 0  # Leeches clinging to you now
var leech_slow := 1.0  # ... and how much they slow you
var leech_drunk := 0.0  # health they drank this run
var _leech_drain := 0.0  # health per second they drink this step
var _leech_tick := 0.0
var sacs_popped := 0
var sacs_hatched := 0
var _meet := {}  # germ types with a name card (enemies.json `card`) met this run: type -> told
var _org_rng := RandomNumberGenerator.new()  # own stream: runs without organs stay byte-identical
var trait_cfg := {}  # bal.trait ({} = none)
var e_lead := {}  # worm segment uid -> the uid it follows
var e_link := {}  # linked germ uid -> its partner's uid (both ways)
var _uid_at := {}  # uid -> index for the worm's leaders (rebuilt each step while there are worms)
var _trait_t := 0.0
var _trait_told := false
var _trait_rng := RandomNumberGenerator.new()
var lull := 0  # timed modes: 0 normal, 1 lull, 2 surge (waves.lulls)
var momentum := 0.0  # Lab: Momentum, 0..1 (builds while moving)
var clot_pool := 0.0  # Lab: Clotting, HP still to heal back
var clot_rate := 0.0
var free_rerolls := 0  # Lab: Free Rerolls left this run
var dodges := 0
# Safety net (balance.safety_net): hits it softened, and (always counted, for
# the sims) hits from a healthy bar that would have left you nearly dead,
# plus the biggest single hit as a share of max HP.
var net_saves := 0
var big_hits := 0
var max_hit_frac := 0.0
var burst_deaths := 0  # deaths within safety_net.burst_window_s of a hit taken from a healthy bar (sims)
var _healthy_hit_t := -99.0
# New-player start (data/onboarding.json, Tutorial): scripted beats, fixed
# offers, an XP boost and the evolution showcase. Null/empty in normal runs.
var tut: Tutorial = null
var forced_offers: Array = []  # queue of offer lists for the next level-ups
var tut_xp_mult := 1.0
# Temporary playtest cheats (Cheats, balance.crazygames.cheats); all off = no effect.
var cheat_god := false  # no damage to you or the nucleus
var cheat_dmg := 1.0  # x damage to hostiles
var cheat_no_spawn := false  # timed modes: no new spawns
var showcase := ""  # weapon the next chest evolves outright (prologue)
var picks := 0  # upgrades picked this run
# Skill moves (balance.skill, D-041): Perfect Dodge, Overdrive, streak buffs,
# Perfect Loop and Clutch Claim. Gameplay effects live here; Main/WorldView
# present them from events and these fields.
var skill: Dictionary = {}
var perfect_t := 0.0  # Perfect Dodge buff time left
var perfect_cd := 0.0
var perfect_dodges := 0
var overdrive_t := 0.0  # Overdrive time left (fast + invulnerable)
var overdrive_cd := 0.0
var overdrives := 0
var dash_chain := 0  # back-to-back dashes so far
var _last_dash_t := -100.0
var _ready_since := 0.0  # when a dash charge last became available
var _od_slip_t := 0.0
var streak_buff := -1  # index into skill.streak_buffs (-1 = none)
var _power_from := 0  # streak count when power last reset (skill.streak_power_breaks_on_hit)
var perfect_loops := 0
var clutch_claims := 0
var _trail_hit := false  # took damage since the current Infection trail started
var claims := 0  # territory claims this run

# --- Abilities (Lab phase 2; data/lab.json abilities). One equipped per run,
# set by equip_ability() before the first step; recharged by kills.
var ability := ""  # stasis | engulf | cloak | mitosis ("" = none)
var ability_lv := 0
var ab: Dictionary = {}  # Lab.ability_stats() for the equipped level
var ab_kills := 0.0  # meter: kills since the last use
var ab_t := 0.0  # time left while active
var ab_uses := 0
var stasis_kills := 0  # kills made during the current Stasis
var cloak_pos := Vector2.ZERO  # where germs last saw you
var ambush_t := 0.0  # after a Cloak: first hit on each germ deals x2
var _ambushed := {}  # enemy uids already ambushed
var _base_radius := 0.0  # player radius before Engulf
var clone_pos := Vector2.ZERO  # Mitosis clone
var _clone_w: Dictionary = {}
var _clone_cd: Dictionary = {}
var _clone_orbit := 0.0
var _clone_echo := -1.0
var _volatile := {}  # enemy uid -> chain generation, for germs killed by the dash (Volatile)

# --- Outbreak meter: kills fill it; when full the player triggers a frenzy ---
var outbreak := 0.0  # 0..1
var outbreak_t := 0.0  # frenzy time left
var outbreaks := 0
var frenzy_kills := 0  # kills during an Outbreak frenzy (they pay extra gold)
var gilded_kills := 0  # gold-coated germs killed (each pays outbreak.gild_gold)

# Kill streak (balance.streak): kills chained within window_s of each other.
# Milestones emit "streak" events, and balance.streak.rewards can hook effects
# onto any streak count (the place for future streak upgrades/abilities).
var streak := 0
var streak_t := 0.0  # seconds since the last kill in the streak
var best_streak := 0
var _streak_hits: Array = []  # milestones reached this step (rewards run after the kill pass)

# Boss Rift (balance.rift): opens a while after an Outbreak; stepping in
# moves the player to a far-off arena in this same World (everything else
# freezes: no clock, spawns, germs, shots, gems, land or waves) to fight the
# Phage Carrier. See the "Boss Rift" section at the end of this file.
const RIFT_NONE := 0
const RIFT_PENDING := 1
const RIFT_OPEN := 2
const RIFT_ACTIVE := 3
const RIFT_CENTER := Vector2(100000, 0)  # the arena, far from everything else
var rift_on := false
var _v_speed := 1.0  # Virulence: germ speed, extra knock resist, enemy shot speed
var _v_resist := 0.0
var _v_shot := 1.0
var rift_state := RIFT_NONE
var rift_timer := 0.0  # pending: until it opens; open: until it closes
var rift_pos := Vector2.ZERO
var rift_t := 0.0  # time inside the arena
var rift_uid := -1  # the Phage Carrier
var rift_grace := 0.0  # after leaving: everything else stays frozen this long
var rift_ejected := false  # the grace is the 1-HP ejection one
var _rift_return := Vector2.ZERO
var _rift_boss_dead := false
var _rift_stash: Array = []  # enemy shots set aside while in the arena
var rb_shot_t := 0.0  # Carrier: spread-shot timer
var rb_stun := 0.0
var m_state := 0  # Seeker Phage: 0 none, 1 tracking, 2 lock, 3 firing
var m_pos := Vector2.ZERO
var m_dir := Vector2.RIGHT
var m_t := 0.0
var m_wait := 0.0
var rifts_opened := 0
var rifts_entered := 0
var rifts_won := 0
var rifts_timeout := 0
var rifts_ejected := 0
var missile_hits_boss := 0
# Rift Power: a run-only ability earned by beating a rift (by strongest weapon).
var rift_power := ""  # lance | barrage | phalanx | heatwave
var rift_power_lv := 0
var rp_kills := 0.0  # meter: kills since the last use
var rp_uses := 0
var _rp_barrage_t := -1.0
var _rp_heat_n := 0
var _rp_heat_t := 0.0
var _rp_phalanx_t := 0.0
var _rp_phalanx_ang := 0.0
var phalanx_points := PackedVector2Array()  # for the view
# Plague Trail (the Outbreak ability): a fading toxic trail behind the player.
var pt_pos := PackedVector2Array()
var pt_age := PackedFloat32Array()
var _plague_tick := 0.0

# --- Evolutions ---
var evolution_defs := {}  # weapon id -> evolution def
var evolved := {}  # weapon id -> evolution id
var _evo_announced := {}
var _nova_echo := -1.0
var _lash_echo := -1.0  # Engulfing Maw: seconds to the second bite
var _lash_dir := Vector2.RIGHT  # the last sweep's direction (the second bite reuses it)
var _clone_lash_echo := -1.0
# --- Interferon Mines (crazygamesv2 V5): dropped where you stand, burst on touch ---
var mine_pos := PackedVector2Array()
var mine_t := PackedFloat32Array()  # seconds since dropped (armed after arm_s, gone after life)
var _mine_slow := 0.0  # how much a burst slows germs (mines stats "slow")
# --- Killer T-Cells (crazygamesv2 V6): helpers that dart at the strongest germ ---
var tc_pos := PackedVector2Array()
var tc_state := PackedInt32Array()  # 0 hover, 1 dart, 2 return
var tc_t := PackedFloat32Array()  # hover: seconds to the next dart
var tc_tgt := PackedVector2Array()  # dart: where it flies (past the germ)
var tc_hit: Array = []  # dart: uids already hit this dart
var _cloning := false  # Mitosis is running the weapon code from the clone
# --- The Army (prototype; balance.army, set_army): cells of finished runs ---
var army: Array = []  # one Dictionary per cell: pos, alive, weapon, w (stats), its own weapon state (_army_swap)
var army_cfg: Dictionary = {}
var army_kills := 0
var _army_on := false  # a cell of the Army is running the weapon code
var _army_dirty := true  # the player's stats changed: theirs follow
# --- Complement Ray (crazygamesv2 V7): a charged beam that pierces a line ---
var ray_charge := -1.0  # seconds left charging (-1 = idle)
var ray_dir := Vector2.RIGHT

# --- Chests (dropped by elites and the boss) ---
var c_pos := PackedVector2Array()
var c_items := PackedInt32Array()
var chest_rewards: Array = []  # [{kind, id, name, desc, level}] of the chest being opened

# --- Items (data/items.json, set_items): gumball, soda, coin. null = none, and nothing changes ---
var items: RunItems = null

# --- Rare pickups ---
const PICKUP_KINDS := ["vacuum", "heal", "bomb"]
var i_pos := PackedVector2Array()
var i_kind := PackedInt32Array()

# --- Weapons ---
var wstats: Dictionary = {}  # weapon id -> final stats (after globals)
var cooldowns: Dictionary = {}
var orbit_angle := 0.0
var orbit_points := PackedVector2Array()
var orbit_size := 0.0

# --- Enemies (struct of arrays) ---
var e_type := PackedInt32Array()
var e_uid := PackedInt32Array()
var e_pos := PackedVector2Array()
var e_knock := PackedVector2Array()
var e_hp := PackedFloat32Array()
var e_maxhp := PackedFloat32Array()
var e_flash := PackedFloat32Array()
var e_timer := PackedFloat32Array()
var e_phase := PackedInt32Array()
var e_dir := PackedVector2Array()
var e_hitcd := PackedFloat32Array()
var e_affix := PackedByteArray()  # elites: AFFIX_* (their extra threat), 0 = none
var e_atimer := PackedFloat32Array()  # affix cooldown / windup timer
var e_aphase := PackedByteArray()  # affix state: 0 ready/cooling, 1 windup (telegraph), 2 acting
var e_adir := PackedVector2Array()  # affix aim (charge direction)
var e_rad := PackedFloat32Array()  # per enemy (elites are bigger)
var e_spd := PackedFloat32Array()
var e_elite := PackedByteArray()
var e_team := PackedByteArray()  # 0 = enemy, 1 = ally (converted, Swarm mode), TEAM_HIDDEN
var e_life := PackedFloat32Array()  # ally lifetime left
var e_slow := PackedFloat32Array()  # seconds of Fever Node slow left
var e_stun := PackedFloat32Array()  # seconds stunned (Clutch Claim): no moving, attacking or contact damage
var e_plague := PackedFloat32Array()  # seconds of Outbreak plague left
var e_gild := PackedByteArray()  # 1 = coated in gold by an Outbreak (pays gild_gold when killed)
var e_cb := PackedByteArray()  # curveball flags (CB_*)
var e_affix2 := PackedByteArray()  # Twin affixes: a second (passive or only active) affix
var e_atimer2 := PackedFloat32Array()  # its timer
var e_hit_t := PackedFloat32Array()  # run time of the last hit (Regrowth)
var _next_uid := 1
var _dead := {}

# --- Player bullets ---
var b_pos := PackedVector2Array()
var b_vel := PackedVector2Array()
var b_dmg := PackedFloat32Array()
var b_pierce := PackedInt32Array()
var b_life := PackedFloat32Array()
var b_rad := PackedFloat32Array()
var b_knock := PackedFloat32Array()
var b_hits: Array = []
var b_ally := PackedByteArray()  # 1 = fired by a Swarm ally (for the damage-share stat)

# --- Enemy shots ---
var s_pos := PackedVector2Array()
var s_vel := PackedVector2Array()
var s_life := PackedFloat32Array()
var s_dmg := PackedFloat32Array()

# --- XP gems ---
var g_pos := PackedVector2Array()
var g_val := PackedFloat32Array()
var g_pull := PackedByteArray()
var g_born := PackedFloat32Array()  # run time each gem dropped (the view's pop-out hop)

var _grid := {}

# --- Territory (prototype 1; null when balance.territory.enabled is false) ---
var terr: Territory = null
var p_on_land := false
var _terr_tick := 0.0

# --- Conversion (prototype 2, Swarm mode; off unless balance.conversion.enabled) ---
var final_minute := false  # timed modes: waves.final_minute_s reached (climax)
var clean_goal := 0  # Disinfection objective (territory.objective): milestones reached
var boss_called := false  # a milestone called the Mother Cell before its scripted time
var _cure_t := -1.0  # objective.boss_kill_wins: seconds from the Mother Cell's death to the win
var cured := false  # won by killing the Mother Cell (Disinfection objective)
var final_speed := 1.0  # germ speed multiplier during the final minute
var conv_on := false
var ally_count := 0
var swarm_power := 0.0  # grows each time a conversion "feeds" a full swarm
var _ally_slot := 0
var _ally_slots := 1
var _ally_snap := Vector2.INF
var conversions := 0
## Swarm orders (balance.conversion.orders): what the allies do. Guard holds
## the bodyguard ring, Hunt spreads out to fight near you, Harvest fetches
## stray XP gems. The HUD's fan-out menu calls set_ally_order().
const ORDER_IDS := ["guard", "hunt", "harvest"]
const ORDER_GUARD := 0
const ORDER_HUNT := 1
const ORDER_HARVEST := 2
var ally_order := ORDER_GUARD
var order_cd := 0.0  # switch cooldown left
var order_changes := 0
var gems_harvested := 0
var _order: Dictionary = {}  # the current order's def
var _gem_claims := PackedVector2Array()  # this frame's harvest targets (so allies spread out)
var _ally_tick := 0.0
var damage_dealt := 0.0  # all damage to hostiles this run (sim / tuning stat)
var ally_damage := 0.0  # the part of it dealt by Swarm allies
var _src := "other"  # who is dealing damage right now (set per system; see damage_by)
const BULLET_SRC := ["bolt", "allies", "towers", "power", "army"]  # b_ally value -> damage source
var damage_by := {}  # source -> effective damage this run (bolt/orbit/nova/chain/allies/towers/dash/land/bomb/outbreak/other)
var kills_by := {}  # source -> killing blows on hostiles this run (same keys as damage_by; WD D1)
var biggest_hit := 0.0
var biggest_src := ""
var _max_er := 72.0

# --- Nucleus mode (tower defence; off unless balance.defense.enabled) ---
var def_on := false
var dcfg: Dictionary = {}  # balance.defense
var core_pos := Vector2.ZERO
var core_hp := 0.0
var core_max := 0.0
var core_r := 0.0
var biomass := 0.0
var wave := 0  # current wave (1-based); 0 before the first
var wave_count := 0
var wave_state := "breather"  # breather | spawning | fighting
var wave_t := 0.0  # breather: time left; fighting: time since spawning ended
var waves_cleared := 0
var tower_defs: Array = []
var pad_pos := PackedVector2Array()
var pad_tower := PackedInt32Array()  # tower type index, -1 = empty pad
var pad_level := PackedInt32Array()
var pad_cd := PackedFloat32Array()
var pad_progress := PackedFloat32Array()  # build ring, 0..1
var _pad_latch := -1  # pad just built on: needs stepping off before the next build
var vent_pos := PackedVector2Array()
var vents_active := PackedInt32Array()  # this wave's vents (next wave's during a breather)
var p_down := 0.0  # > 0 while the player is reforming at the nucleus
var free_mode := false  # endless waves after winning
var tower_orbs := PackedVector2Array()  # Antibody Post orbs (for drawing)
var tower_orb_r := PackedFloat32Array()
var tower_orb_type := PackedInt32Array()
var _tower_spin := 0.0
var towers_built := 0
var _core_tick := 0.0


func _init(game_data: Dictionary, seed_value: int, meta: Dictionary = {}) -> void:
	data = game_data
	bal = data.balance
	rng.seed = seed_value
	_side_rng.seed = seed_value * 7919 + 17
	_sym_rng.seed = seed_value * 104729 + 31
	_org_rng.seed = seed_value * 15485863 + 7
	_trait_rng.seed = seed_value * 32452843 + 11
	meta_bonus = meta
	run_length = float(bal.run_length_s)
	_max_er = float(bal.perf.max_enemy_radius)
	for e in data.enemies:
		enemy_idx[e.id] = enemy_defs.size()
		enemy_defs.append(e)
		_tbeh.append(int(BEHAVIORS.get(e.behavior, BEH_CHASE)))
	var mode_id: String = str(bal.get("mode_id", ""))
	upgrade_list = []
	for u in data.upgrades:
		upgrade_defs[u.id] = u
		if not u.has("modes") or u.modes.has(mode_id):
			if u.type == "weapon" and (not bal.deck.has(u.id) if bal.has("deck") else u.has("arsenal")):
				continue  # the weapon deck (GameData.apply_deck): only equipped weapons; with no deck, never a bought-only weapon
			upgrade_list.append(u)
	conv_on = bal.has("conversion") and bal.conversion.get("enabled", false)
	rift_on = bal.has("rift") and bal.rift.get("enabled", false)
	var vd: Dictionary = bal.get("difficulty", {})  # Virulence modifiers (GameData.apply_virulence)
	_v_speed = float(vd.get("enemy_speed_mult", 1.0))
	_v_resist = float(vd.get("knock_resist_add", 0.0))
	_v_shot = float(vd.get("shot_speed_mult", 1.0))
	if conv_on:
		_order = bal.conversion.orders[ORDER_IDS[ally_order]]
	for ev in data.get("evolutions", []):
		evolution_defs[ev.weapon] = ev
	var by_id := {}
	for e in enemy_defs:
		by_id[e.id] = e
	dm = bal.get("daily", {})
	if not dm.is_empty():
		_setup_daily()
	director = SpawnDirector.new(data.waves, by_id, _wave_rng)
	director.crowd_count = _near_crowd
	if bal.has("territory") and bal.territory.get("enabled", false):
		terr = Territory.new(bal.territory)
		dish_r = terr.radius
	if bal.has("defense") and bal.defense.get("enabled", false):
		_setup_defense()
	p_radius = float(bal.player.radius)
	xp_next = Progression.xp_needed(bal, 1)
	owned[bal.start_weapon] = 1
	if not dm.is_empty():
		_daily_kit()
	lab_cfg = data.get("lab", {}).get("tuning", {})
	skill = bal.get("skill", {})
	elite_cfg = data.waves.get("elites", {})
	rush_cfg = elite_cfg.get("rush", {})
	for m in data.get("meta", []):  # max evolution bonus per weapon (offer_bias)
		if str(m.stat).begins_with("evo_"):
			_evo_cap[str(m.stat).trim_prefix("evo_")] = float(m.per_level) * m.costs.size()
	for e in data.enemies:
		if e.behavior == "boss":
			boss_def = e
	_boss_slam_cd = float(boss_def.get("slam_every_s", 6.5))
	org = bal.get("hazard", {})
	trait_cfg = bal.get("trait", {})
	_trait_t = 0.0  # the first group arrives as soon as first_s is reached
	_boss_fight = bal.get("boss_fight", {})
	_devour = bal.get("devour", {})
	for e in data.enemies:
		if e.behavior == "boss" and e.has("sig"):
			_boss_sig_cd = float(e.sig.get("first_s", 5.0))  # a breath after she lands before her first move
	_entrance = bal.get("boss_entrance", {})
	if not org.is_empty():
		_hz_t = float(org.get("first_s", 15.0))
		flow_angle = _org_rng.randf() * TAU
		_flow_to = flow_angle
		_flow_t = float(org.get("shift_every_s", 20.0))
		_flow_germ = float(org.get("germ_share", 0.5))
		_flow_gem = float(org.get("gem_share", 1.0))
	cb = bal.get("curveballs", {})
	_cb_frag = cb.get("fragments", {})
	_cb_shield = cb.get("shielded", {})
	_cb_regrow = cb.get("regrowth", {})
	_cb_cmd = cb.get("commander", {})
	_cb_resist = cb.get("resistance", {})
	_cb_daughter = cb.get("daughter", {})
	_recompute_stats()
	_apply_outbreak_tiers()
	var sc: Dictionary = bal.get("symptoms", {})
	sym_on = not sc.is_empty() and int(bal.get("virulence", 1)) >= int(sc.get("from_virulence", 99)) and str(bal.get("mode_id", "")) != "prologue"
	sym_next = float(sc.get("first_s", 45.0))
	if float(stats.get("head_start", 0.0)) > 0.0:
		_head_start()
	free_rerolls = int(stats.get("free_rerolls", 0.0)) + int(bal.get("free_rerolls", 0)) + int(dm.get("free_rerolls", 0))  # campaign: one per stage
	var bloom := int(stats.get("start_levels", 0.0))  # Lab: Early Bloom
	if bloom > 0:
		level += bloom
		pending_levelups += bloom
		xp_next = Progression.xp_needed(bal, level)
	if bal.get("outbreak", {}).get("enabled", false):
		outbreak = clampf(float(stats.get("start_meters", 0.0)), 0.0, 0.99)  # Lab: Ready to Go
	p_hp = p_max_hp
	p_dash_charges = dash_max_charges()  # permanent extra charges start full


# ===================================================================== API

func step(dt: float, move: Vector2) -> void:
	if state != "playing":
		return
	if rift_state == RIFT_ACTIVE or rift_grace > 0.0:
		_step_rift(dt, move)
		return
	time += dt
	if tut != null:
		tut.update(self, dt)
		if state != "playing":
			return
	if _cure_t >= 0.0:
		_cure_t -= dt
		if _cure_t <= 0.0:
			state = "won"
			cured = true
			_emit({"type": "victory", "cured": true})
			return
	if time >= run_length and not def_on:
		state = "won"
		_emit({"type": "victory"})
		return
	if not final_minute and not def_on and time >= float(data.waves.get("final_minute_s", INF)):
		final_minute = true
		final_speed = float(data.waves.get("final_speed_mult", 1.0))
		_emit({"type": "final_minute"})
	if p_down > 0.0:
		_update_down(dt)
	else:
		_src = "dash"  # Lunge and the Afterimage decoy hit from here
		var tp := Prof.t()
		_update_player(dt, move)
		Prof.add("sim.player", tp)
		_src = "other"
	if items != null:
		items.step(self, dt)
	if ability != "":
		_update_ability(dt)
	if not dm_power.is_empty():
		_update_daily_power(dt)
	var frozen := stasis_on()  # Stasis: germs, their shots and spawns stand still
	if rift_on:
		_update_rift_portal(dt)
		if rift_state == RIFT_ACTIVE:
			return  # just stepped in: the arena starts next step
		_src = "power"
		_update_rift_power(dt)
		_src = "other"
	if order_cd > 0.0:
		order_cd = maxf(order_cd - dt, 0.0)
	if streak > 0:
		streak_t += dt
		if streak_t > float(bal.streak.window_s):
			_emit({"type": "streak_end", "n": streak, "best": streak >= best_streak})
			streak = 0
			streak_buff = -1
			_power_from = 0
	if outbreak_t > 0.0:
		outbreak_t -= dt
		if outbreak_t <= 0.0:
			outbreak_t = 0.0
			_emit({"type": "outbreak_end"})
	elif bool(bal.get("outbreak", {}).get("auto", false)) and outbreak_ready() and tut == null and (boss_landed_t < 0.0 or time - boss_landed_t > 4.0) and _cure_t < 0.0:
		trigger_outbreak()  # campaign: the Surge fires itself when the meter is full (no button)
	if terr != null:
		_src = "land"
		_update_territory(dt)
		_src = "other"
	if def_on:
		_update_pads(dt)
		if not frozen:
			_update_waves(dt)
		if state != "playing":
			return
	elif not frozen and not cheat_no_spawn:
		var ts := Prof.t()
		if not dm.is_empty():
			_update_daily(dt)
		_update_lull()
		if boss_arrive_t > 0.0:
			_update_boss_arrival(dt)
		if not _boss_fight.is_empty():  # campaign: the boss fight is the event (balance.boss_fight)
			var fighting := boss_index >= 0
			director.no_elites = fighting and not bool(_boss_fight.get("elites", true))
			director.budget_mult = _base_budget_mult * (float(_boss_fight.get("budget_mult", 1.0)) if fighting else 1.0)
			var lw: Dictionary = _boss_fight.get("landing_wave", {})
			if fighting and not _land_wave_done and not lw.is_empty() and boss_landed_t >= 0.0 and time - boss_landed_t >= float(lw.get("delay_s", 4.0)):
				_land_wave_done = true  # a ring of fodder after her landing cleared the dish (critic round 7: area weapons had nothing to hit)
				var n := int(lw.count)
				var a0 := rng.randf() * TAU
				for k in n:
					_add_enemy(str(lw.enemy), _valid_spawn(p_pos + Vector2.from_angle(a0 + TAU * k / n) * float(lw.get("radius", 420.0))))
		_spawn(dt)
		Prof.add("sim.spawn", ts)
	if sym_on and not frozen and tut == null:
		_update_symptoms(dt)
	if (not org.is_empty() or not hz_kind.is_empty()) and not frozen:
		_update_organ(dt)
	if not trait_cfg.is_empty() and not frozen:
		_update_trait(dt)
	if not _meet.is_empty():
		_tell_germs()
	if frozen:
		leech_n = 0  # Stasis: they let go (and lose you if you walk off)
		leech_slow = 1.0
	var tg := Prof.t()
	_rebuild_grid()
	Prof.add("sim.grid", tg)
	var te := Prof.t()
	if frozen:
		_tick_frozen(dt)
	else:
		_update_enemies(dt)
	Prof.add("sim.enemies", te)
	if ally_count > 0 and not frozen:
		_update_ally_combat(dt)
	_src = "outbreak"
	_update_plague(dt)
	_src = "other"
	if not _cb_resist.is_empty():
		_update_resist(dt)
	if p_down <= 0.0:
		var tw := Prof.t()
		_update_weapons(dt)
		if clone_on():
			_clone_weapons(dt)
		Prof.add("sim.weapons", tw)
		if not army.is_empty():
			tw = Prof.t()
			_update_army(dt)
			Prof.add("sim.army", tw)
		_src = "other"
	else:
		orbit_points.clear()
	if def_on:
		_src = "towers"
		_update_towers(dt)
		_src = "other"
	var tb := Prof.t()
	_update_bullets(dt)
	Prof.add("sim.bullets", tb)
	tb = Prof.t()
	if not frozen:
		_update_enemy_shots(dt)
	Prof.add("sim.shots", tb)
	tb = Prof.t()
	_process_dead()
	if _landing_clear:  # one magnet pulse on her shockwave's own drops (critic round 5: pulling every old gem too stacked 3-6 level-ups)
		for g in range(mini(_land_g0, g_pull.size()), g_pull.size()):
			g_pull[g] = 1
	_landing_clear = false
	if _purge_r >= 0.0:
		if _purge_wait > 0.0:
			_purge_wait -= dt
		else:
			_update_purge(dt)
	Prof.add("sim.dead", tb)
	if not _streak_hits.is_empty():
		_streak_rewards()
	tb = Prof.t()
	if not frozen and not (ability == "engulf" and ab_t > 0.0):
		_contact_damage()
	Prof.add("sim.contact", tb)
	if def_on and not frozen:
		_update_core(dt)
	if p_down <= 0.0:
		tb = Prof.t()
		_update_gems(dt)
		_src = "bomb"
		_update_pickups()
		_src = "other"
		Prof.add("sim.gems", tb)
	if pending_levelups > 0 and state == "playing" and not _banking():
		_open_levelup()


func choose_upgrade(id: String) -> void:
	if state != "levelup" or not offers.has(id):
		return
	_apply_level(id)
	var mutated := is_mutated(id) and next_level_of(id) <= Upgrades.max_level(upgrade_defs[id])
	for k in (int(lab_cfg.get("mutation_levels", 2)) - 1 if mutated else 0):
		if next_level_of(id) <= Upgrades.max_level(upgrade_defs[id]):
			_apply_level(id)
	pending_levelups -= 1
	picks += 1
	offers = []
	mutated_offer = ""
	mutation_all = false
	side_offer = ""
	state = "playing"
	_emit({"type": "upgrade", "id": id, "level": owned[id]})
	if pending_levelups > 0:
		_open_levelup()


## Level-ups are banked (balance.upgrades.bank_levelups): they don't pause the
## game; the player opens the picker when it suits them.
func _banking() -> bool:
	return bool(bal.upgrades.get("bank_levelups", false))


## Opens the picker for a banked level-up. Returns true if it opened.
func open_banked() -> bool:
	if state != "playing" or pending_levelups <= 0:
		return false
	if not _kept_offers.is_empty() and _kept_still_valid():
		# "Later" kept these: show the same cards again (no free reroll).
		offers = _kept_offers
		mutated_offer = _kept_mutated
		mutation_all = _kept_mutation_all
		_kept_offers = []
		state = "levelup"
		_emit({"type": "level_up", "level": level})
		return true
	if not _kept_offers.is_empty():
		_lu_count -= 1  # the kept level-up is rolled again: still the same one in the MUTATION count
	_kept_offers = []
	_open_levelup()
	return state == "levelup"


## Kept offers are still pickable (a chest may have maxed one meanwhile).
func _kept_still_valid() -> bool:
	for id in _kept_offers:
		if next_level_of(id) > Upgrades.max_level(upgrade_defs[id]):
			return false
	return true


## Closes the picker keeping the remaining level-ups banked ("Later").
func close_levelup() -> void:
	if state == "levelup":
		_kept_offers = offers
		_kept_mutated = mutated_offer
		_kept_mutation_all = mutation_all
		offers = []
		state = "playing"


## Starts scripted beats (Tutorial) in this run: the prologue or a mode coach.
func start_tutorial(beats: Array, opts: Dictionary = {}) -> void:
	tut = Tutorial.new(beats, opts)
	if opts.has("showcase"):
		showcase = str(opts.showcase)


## The prompt the tutorial wants shown ({} = none).
func coach() -> Dictionary:
	return tut.prompt if tut != null and not tut.done else {}


## A Lancer (dash germ) near you is winding up or lunging: the tutorial's
## "DASH now" moment.
func lancer_lunging() -> bool:
	for i: int in query(p_pos, 380.0):
		if e_team[i] == 0 and _tbeh[e_type[i]] == BEH_DASH and e_phase[i] >= 1:
			return true
	return false


## One level-up for free (a tutorial beat makes sure the picker has one).
func grant_level() -> void:
	level += 1
	xp_next = Progression.xp_needed(bal, level)
	pending_levelups += 1
	_emit({"type": "level_gained", "level": level, "banked": pending_levelups})


## A fixed offer list (tutorial): cards that can still level up, topped up
## from the normal roll so the picker always has its usual count.
func _forced(row: Array, rolled: Array) -> Array:
	var out := []
	var n := maxi(rolled.size(), mini(row.size(), int(bal.upgrades.offers_per_level)))
	for id in row:
		if upgrade_defs.has(id) and next_level_of(id) <= Upgrades.max_level(upgrade_defs[id]) and upgrade_list.has(upgrade_defs[id]):
			out.append(id)
	for id in rolled:
		if out.size() >= n:
			break
		if not out.has(id):
			out.append(id)
	return out


## Prologue chest: the showcase weapon jumps to max, its partner is added if
## missing, and the chest's reward is the evolution.
func _showcase_chest() -> void:
	var ev: Dictionary = evolution_defs[showcase]
	var partner := str(ev.requires)
	var wmax := Upgrades.max_level(upgrade_defs[showcase])
	if int(owned.get(showcase, 0)) < wmax:
		while int(owned.get(showcase, 0)) < wmax:
			_apply_level(showcase)
		chest_rewards.append({"kind": "upgrade", "id": showcase, "name": upgrade_defs[showcase].name, "desc": Upgrades.describe(upgrade_defs[showcase], wmax), "level": wmax})
	if partner != "" and not owned.has(partner):  # overhaul: no partner
		_apply_level(partner)
		chest_rewards.append({"kind": "upgrade", "id": partner, "name": upgrade_defs[partner].name, "desc": Upgrades.describe(upgrade_defs[partner], 1), "level": 1})


## Starts a dash if it is off cooldown. Returns true if it dashed.
func dash() -> bool:
	if state != "playing" or p_dash_charges <= 0 or p_down > 0.0 or (items != null and items.riding()):
		return false
	var pl: Dictionary = bal.player
	p_dash_dir = p_move.normalized() if p_move.length_squared() > 0.01 else p_facing
	var perfect := _perfect_threat() if p_iframes <= 0.0 and perfect_cd <= 0.0 else ""
	_dash_chain_step()
	p_dash_t = float(pl.dash_s)
	p_dash_charges -= 1
	if p_dash_cd <= 0.0:
		p_dash_cd = dash_cooldown()
	p_iframes = maxf(p_iframes, float(pl.dash_iframes_s))
	_dash_hits = {}
	_devour_n = 0
	_devour_heal = 0.0
	_devour_cut = 0.0
	dashes += 1
	var decoy_lv := float(stats.get("dash_decoy", 0.0))
	if decoy_lv > 0.0 and decoy_cd <= 0.0:
		decoy_pos = p_pos
		decoy_t = float(pl.decoy_s)
		# Only the Afterimage card's own level 2+ shortens the cooldown; the
		# permanent Ghost Trail only grows the burst (it used to count too,
		# so card Lv1 could already act like Lv2).
		var cut := float(pl.decoy_cooldown_per_level) * (1.0 if int(owned.get("afterimage", 0)) >= 2 else 0.0)
		decoy_cd = float(pl.decoy_cooldown_s) - cut
		_emit({"type": "decoy", "pos": p_pos})
	_emit({"type": "dash", "pos": p_pos, "dir": p_dash_dir})
	if dm_power.has("dash_stop"):
		dash_stop_t = float(dm_power.dash_stop)  # today's power: Time Stopper
	if perfect != "":
		_perfect_dodge(perfect)
	if p_dash_charges > 0:
		_ready_since = time  # still have a charge: ready again right away
	if dash_chain >= int(skill.get("overdrive", {}).get("chain", 99)) and overdrive_cd <= 0.0:
		_start_overdrive()
	return true


func can_dash() -> bool:
	return p_dash_charges > 0


## Items this run can use: `bring` = item ids for the slots; `free` = the
## daily's own item (one more when a boss falls, never from your stock);
## `have` = id -> how many you could use.
func set_items(cfg: Dictionary, bring: Array, seed_value: int, free: bool = false, have: Dictionary = {}) -> void:
	items = RunItems.new(cfg, bring, seed_value, free, have)
	var bx := float(bal.perf.get("spawn_box_x", 0.0))
	if bx > 60.0:
		items.view_half = Vector2(bx, float(bal.perf.get("spawn_box_y", bx))) - Vector2(60, 60)


func use_item(k: int) -> bool:
	return items != null and items.use(self, k)


func dash_max_charges() -> int:
	return 1 + int(stats.get("dash_charges", 0.0))


## Card and permanent cooldown cuts multiply (each always helps; adding them
## used to hit the 0.4x floor, so Adrenaline Lv3 could do nothing).
func dash_cooldown() -> float:
	var meta_cut := float(meta_bonus.get("dash_cd", 0.0))
	var card_cut := float(stats.get("dash_cd", 0.0)) - meta_cut
	var pen := 1.0 + float(stats.get("dash_cd_pen", 0.0))  # Lab: Twin Flagella
	return float(bal.player.dash_cooldown_s) * maxf(0.3, (1.0 - meta_cut) * (1.0 - card_cut)) * pen


## Called when the chest reveal has been shown. Rewards were already applied.
func close_chest() -> void:
	if state != "chest":
		return
	chest_rewards = []
	state = "playing"
	if pending_levelups > 0 and not _banking():
		_open_levelup()


## Weapons that are maxed and have their paired passive (none with the
## overhaul: requires ""), not yet evolved. None once a run has its
## `upgrades.max_evolutions` (absent or 0 = no limit).
func ready_evolutions() -> Array:
	var out := []
	var cap := int(bal.upgrades.get("max_evolutions", 0))
	if cap > 0 and evolved.size() >= cap:
		return out
	for wid in evolution_defs:
		var ev: Dictionary = evolution_defs[wid]
		if evolved.has(wid) or (str(ev.requires) != "" and not owned.has(ev.requires)):  # "" = the weapon alone (overhaul)
			continue
		if int(owned.get(wid, 0)) >= Upgrades.max_level(upgrade_defs[wid]):
			out.append(wid)
	return out


## Mutation Lab: this offer gives 2 levels at once (the one mutated card, or
## every card on an overhaul MUTATION level-up).
func is_mutated(id: String) -> bool:
	return id != "" and (id == mutated_offer or mutation_all)


func is_elite(i: int) -> bool:
	return e_elite[i] == 1


func reroll_offers() -> void:
	if state == "levelup":
		offers = _roll()
		_pick_mutation()


func revive() -> void:
	if state != "dead":
		return
	revives_used += 1
	p_hp = p_max_hp * float(bal.revive.hp_frac)
	p_iframes = float(bal.revive.iframes_s)
	state = "playing"
	var r := float(bal.revive.clear_radius)
	_rebuild_grid()
	for i: int in query(p_pos, r):
		if enemy_defs[e_type[i]].behavior == "boss":
			e_knock[i] += (e_pos[i] - p_pos).normalized() * 400.0
		else:
			_src = "revive"  # not shown in the results' damage breakdown
			_damage(i, 1.0e6, Vector2.ZERO, false)
			_src = "other"
	s_pos.clear(); s_vel.clear(); s_life.clear(); s_dmg.clear()
	_process_dead()
	_emit({"type": "nova", "pos": p_pos, "radius": r})
	_emit({"type": "revive"})


func next_level_of(id: String) -> int:
	return int(owned.get(id, 0)) + 1


## The stage's boss is dead and the win is on its way.
func cure_running() -> bool:
	return _cure_t >= 0.0


func enemy_count() -> int:
	return e_pos.size()


## Hostile enemies only (excludes converted allies).
func hostile_count() -> int:
	return e_pos.size() - ally_count


## Hostiles on screen or about to be (SpawnDirector's minimum crowd): those you
## have outrun still live far behind, but they don't fill the screen.
func _near_crowd() -> int:
	var bx := float(bal.perf.get("spawn_box_x", 0.0))
	var half := Vector2(bx, float(bal.perf.get("spawn_box_y", bx))) if bx > 0.0 else Vector2(480.0, 760.0)  # landscape: the spawn box; else a phone's view and a margin
	var r := Rect2(p_pos - half, half * 2.0).grow(130.0)
	var n := 0
	for i in e_pos.size():
		if e_team[i] == 0 and r.has_point(e_pos[i]):
			n += 1
	return n


func is_ally(i: int) -> bool:
	return e_team[i] == 1


func enemy_radius(i: int) -> float:
	return e_rad[i]


## Indices of enemies whose circle overlaps the circle (center, radius).
## team 0 = hostile enemies (default), 1 = allies.
func query(center: Vector2, radius: float, team: int = 0) -> Array:
	var out := []
	var r := radius + _max_er
	var x0 := floori((center.x - r) / CELL)
	var x1 := floori((center.x + r) / CELL)
	var y0 := floori((center.y - r) / CELL)
	var y1 := floori((center.y + r) / CELL)
	for cx in range(x0, x1 + 1):
		var kx := (cx + 32768) * 65536 + 32768  # _key() inlined (W8)
		for cy in range(y0, y1 + 1):
			var cell: Variant = _grid.get(kx + cy)
			if cell == null:
				continue
			for i: int in cell:
				if e_team[i] != team:
					continue
				var rr := radius + e_rad[i]
				if e_pos[i].distance_squared_to(center) <= rr * rr:
					out.append(i)
	return out


# ================================================================ internals

func _emit(ev: Dictionary) -> void:
	if emit_events:
		if _army_on:
			ev["army"] = true  # quieter and fainter than your own (Main, WorldView)
		events.append(ev)


func _recompute_stats() -> void:
	var bonus := meta_bonus
	if not side_bonus.is_empty():  # Side Effects ride on top of the permanent bonus
		bonus = meta_bonus.duplicate()
		for k in side_bonus:
			bonus[k] = float(bonus.get(k, 0.0)) + float(side_bonus[k])
	stats = Upgrades.global_stats(upgrade_defs, owned, bonus)
	p_max_hp = (float(bal.player.max_hp) + float(stats.max_hp)) * maxf(0.1, 1.0 + float(stats.get("max_hp_pct", 0.0)))
	wstats.clear()
	for id in owned:
		var def: Dictionary = upgrade_defs[id]
		if def.type != "weapon":
			continue
		wstats[id] = _weapon_stats(id, owned[id], evolved.has(id))
		if not cooldowns.has(id):
			cooldowns[id] = 0.5
	_army_dirty = true
	if clone_on():
		_build_clone_weapons()


## A weapon's numbers at `lv` (evolved or not) with your current bonuses.
func _weapon_stats(id: String, lv: int, evo: bool) -> Dictionary:
	var w := Upgrades.stats_at(upgrade_defs[id], lv)
	if evo:
		var ev: Dictionary = evolution_defs[id]
		for k in ev.stats:
			w[k] = float(w.get(k, 0.0)) + float(ev.stats[k])
		for k in ["heal_on_hit", "pulses", "forks", "bites", "chain", "beams"]:
			if ev.has(k):
				w[k] = float(ev[k])
		# Evolution strength (shop "evo_<weapon>" tiers): the evolved
		# weapon's damage (and Immune Wall's healing) x evolution_power().
		var ep := evolution_power(id)
		if w.has("damage"):
			w.damage *= ep
		if w.has("heal_on_hit"):
			w.heal_on_hit *= ep
	var dmg_mult := 1.0 + float(stats.might) + float(stats.get("arsenal", 0.0)) * _weapons_owned()  # Lab: Arsenal
	var cd_mult := haste_mult(float(stats.haste))
	if w.has("damage"):
		w.damage *= dmg_mult
	if w.has("cooldown"):
		w.cooldown = maxf(0.1, w.cooldown * cd_mult)
	if w.has("count"):
		w.count += float(stats.amount)
	if w.has("jumps"):
		w.jumps += float(stats.amount)
	if dm_power.has("size"):  # today's power: Giant Weapons
		var big := float(dm_power.size)
		for k in ["area", "size", "width", "trigger"]:
			if w.has(k):
				w[k] = float(w[k]) * big
		for k in ["orbit_radius", "jump_range"]:  # reach grows less than size
			if w.has(k):
				w[k] = float(w[k]) * (0.5 + 0.5 * big)
		if id == "lash":
			w.range = float(w.range) * (0.4 + 0.6 * big)
	return w


## Cooldown multiplier for a weapon speed bonus. The shop and the cards reach
## +65% (x0.35); anything past that (the Lab's Overclock) still helps, by a
## smaller step each time, instead of doing nothing (B-018).
static func haste_mult(h: float) -> float:
	return 1.0 - h if h <= 0.65 else 0.35 * maxf(0.5, 1.0 - (h - 0.65))


func _update_player(dt: float, move: Vector2) -> void:
	var m := move.limit_length(1.0)
	p_move = m
	if p_dash_charges < dash_max_charges():
		p_dash_cd -= dt
		if p_dash_cd <= 0.0:
			if p_dash_charges == 0:
				_ready_since = time  # Overdrive: the chain allows gap_s from now
			p_dash_charges += 1
			p_dash_cd = dash_cooldown() if p_dash_charges < dash_max_charges() else 0.0
	else:
		p_dash_cd = 0.0
	if decoy_cd > 0.0:
		decoy_cd -= dt
	_update_skill(dt)
	if shield_cd > 0.0:
		shield_cd -= dt
	if inflame_t > 0.0:
		inflame_t = maxf(0.0, inflame_t - dt)
	if float(stats.get("ram", 0.0)) > 0.0:
		_update_ram(dt)
	if p_pull != Vector2.ZERO and p_dash_t <= 0.0 and not (items != null and items.riding()):
		p_pos += p_pull * dt  # Magnet elites / the Mother Cell drag you in
	if flow != Vector2.ZERO and p_dash_t <= 0.0:
		p_pos += flow * dt  # Bloodstream: the current carries you
	if float(stats.get("momentum", 0.0)) > 0.0:
		var build := float(lab_cfg.get("momentum_build_s", 2.0))
		momentum = clampf(momentum + (dt / build if m.length_squared() > 0.09 else -dt * 2.0 / build), 0.0, 1.0)
	if clot_pool > 0.0:
		var h := minf(clot_pool, clot_rate * dt)
		clot_pool -= h
		p_hp = minf(p_max_hp, p_hp + h)
	if decoy_t > 0.0:
		decoy_t -= dt
		if decoy_t <= 0.0:
			_decoy_blast()
	if items != null and items.riding():
		items.ride(self, dt, m)  # Shaken Soda: you only steer
	elif p_dash_t > 0.0:
		p_dash_t -= dt
		p_pos += p_dash_dir * float(bal.player.dash_speed) * dt
		if bool(_devour.get("enabled", false)):
			_devour_hits()
			if leech_n > 0:  # the ones holding on go down first, on whichever side they sit
				for i in e_pos.size():
					if e_phase[i] == 3 and e_hp[i] > 0.0 and e_team[i] == 0 and _tbeh[e_type[i]] == BEH_LEECH:
						_swallow(i)
		if float(stats.get("dash_damage", 0.0)) > 0.0:
			_lunge_hits()
		if float(stats.get("dash_phase", 0.0)) > 0.0:
			_block_shots(p_pos, float(lab_cfg.get("phase_radius", 34.0)))  # Lab: Phase
		if p_dash_t <= 0.0 and float(stats.get("slipstream", 0.0)) > 0.0:
			slip_t = float(lab_cfg.get("slip_s", 1.5))  # Lab: Slipstream
			_slip_hits = {}
			_emit({"type": "slipstream", "pos": p_pos})
		# Leave the dash still moving that way (eases out instead of a dead stop).
		p_vel = p_dash_dir * float(bal.player.speed) * (1.0 + float(stats.move))
	else:
		var spd := float(bal.player.speed) * (1.0 + float(stats.move) + skill_buff("speed")) * sym_player_speed * p_slow_mult * leech_slow
		if overdrive_t > 0.0:
			spd *= float(skill.overdrive.get("speed_mult", 2.0))
		if slip_t > 0.0:
			slip_t -= dt
			spd *= 1.0 + float(lab_cfg.get("slip_speed", 0.3))
			_slip_wake()
		var target := m * spd
		var pl: Dictionary = bal.player
		# A touch of weight: reach full speed in accel_s, stop in decel_s.
		var ease_s := float(pl.get("accel_s", 0.0)) if target.length_squared() >= p_vel.length_squared() * 0.98 else float(pl.get("decel_s", 0.0))
		p_vel = p_vel.move_toward(target, spd / ease_s * dt) if ease_s > 0.0 else target
		p_pos += p_vel * dt
	if m.length_squared() > 0.01:
		p_facing = m.normalized()
	var regen := float(bal.player.regen) + float(stats.regen)
	p_pos = _in_dish(p_pos, p_radius)
	if terr != null:
		p_on_land = terr.is_owned(p_pos)
		if p_on_land:
			regen += float(bal.territory.player_regen)
	if regen > 0.0:
		p_hp = minf(p_max_hp, p_hp + regen * dt)
	if p_iframes > 0.0:
		p_iframes -= dt


func _spawn_point() -> Vector2:
	if def_on:
		return _vent_point()
	if float(bal.perf.get("spawn_box_x", 0.0)) > 0.0:
		return _box_spawn_point()
	var a := rng.randf() * TAU
	var d := rng.randf_range(float(bal.perf.spawn_min_distance), float(bal.perf.spawn_max_distance))
	var p := p_pos + Vector2(cos(a), sin(a)) * d
	if terr == null:
		return p
	# In the dish: off-screen, inside the rim and never on our land.
	for attempt in 12:
		if p.length() < terr.radius - 40.0 and not terr.is_owned(p):
			return p
		a = rng.randf() * TAU
		d = rng.randf_range(float(bal.perf.spawn_min_distance) * 0.8, float(bal.perf.spawn_max_distance))
		p = p_pos + Vector2(cos(a), sin(a)) * d
	# Fallback: a random point on the rim.
	a = rng.randf() * TAU
	return Vector2(cos(a), sin(a)) * (terr.radius - 60.0)


## A wide (landscape) view: spawns on a box just outside it instead of a
## circle, so germs arrive from the top and bottom as soon as from the sides
## (a circle big enough for the sides is far off-screen above and below).
## perf.spawn_box_x/_y = the box's half size around the player, plus up to
## spawn_max - spawn_min further out. 0 (every build but CrazyGames
## landscape) = the circle. Same RNG draws per point as the circle.
func _box_spawn_point() -> Vector2:
	for attempt in 12:
		var bx := float(bal.perf.spawn_box_x)
		var by := float(bal.perf.get("spawn_box_y", bx))
		var r := rng.randf() * 4.0 * (bx + by)
		var extra := rng.randf_range(0.0, maxf(float(bal.perf.spawn_max_distance) - float(bal.perf.spawn_min_distance), 0.0))
		var off: Vector2
		if r < 2.0 * bx:
			off = Vector2(r - bx, -by - extra)
		elif r < 4.0 * bx:
			off = Vector2(r - 3.0 * bx, by + extra)
		elif r < 4.0 * bx + 2.0 * by:
			off = Vector2(-bx - extra, r - 4.0 * bx - by)
		else:
			off = Vector2(bx + extra, r - 4.0 * bx - 3.0 * by)
		var p := p_pos + off
		if terr == null or (p.length() < terr.radius - 40.0 and not terr.is_owned(p)):
			return p
	var a := rng.randf() * TAU  # the dish: a random point on the rim
	return Vector2(cos(a), sin(a)) * (terr.radius - 60.0)


## Where a spawn ring at angle `a` sits: the circle, or with a spawn box the
## point on the box in that direction (an off-screen rectangle of germs).
func _ring_offset(a: float) -> Vector2:
	var dir := Vector2(cos(a), sin(a))
	var bx := float(bal.perf.get("spawn_box_x", 0.0))
	if bx <= 0.0:
		return dir * float(bal.perf.spawn_min_distance)
	var by := float(bal.perf.get("spawn_box_y", bx))
	return dir * minf(bx / maxf(absf(dir.x), 0.0001), by / maxf(absf(dir.y), 0.0001))


## Ring spawns and splits can land on bad spots in the dish; fix them up.
func _valid_spawn(p: Vector2) -> Vector2:
	if terr == null:
		return p
	if p.length() > terr.radius - 40.0 or terr.is_owned(p):
		return _spawn_point()
	return p


func _spawn(dt: float) -> void:
	for order in director.update(dt, time, hostile_count()):
		var n := int(order.count)
		var od: Dictionary = enemy_defs[enemy_idx[order.id]]
		if od.has("alive_max"):  # only so many of the special germs at once
			n = mini(n, int(od.alive_max) - _alive_of(enemy_idx[order.id]))
			if n <= 0:
				continue
		if od.has("spawn_dist"):  # an Egg Sac grows on the floor near you, in view
			for k in n:
				var at := _valid_spawn(p_pos + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(float(od.spawn_dist[0]), float(od.spawn_dist[1])))
				_add_enemy(order.id, at)
				if od.behavior != "mimic":  # (that one doesn't announce itself)
					_emit({"type": "sac_in", "pos": at})
			continue
		match order.pattern:
			"ring":
				var a0 := rng.randf() * TAU
				var rr := float(order.get("radius", 0.0))  # a set ring radius (the campaign's opening), else the spawn edge
				for k in n:
					var a := a0 + TAU * k / n
					_add_enemy(order.id, _valid_spawn(p_pos + (Vector2.from_angle(a) * rr if rr > 0.0 else _ring_offset(a))))
			"single":
				var elite: bool = order.get("elite", false)
				if not elite and enemy_defs[enemy_idx[order.id]].behavior == "boss" and not _entrance.is_empty() and boss_arrive_t < 0.0:
					# Campaign: she lands near you on screen after a telegraph (critic round 2: she used to walk in from a corner).
					boss_arrive_t = float(_entrance.get("warn_s", 1.2))
					var la := Vector2.from_angle(rng.randf() * TAU)
					boss_arrive_at = _valid_spawn(p_pos + Vector2(la.x, la.y * float(_entrance.get("y_squash", 0.6))) * float(_entrance.get("dist", 340.0)))  # flatter: in view on a wide screen
					_emit({"type": "boss_incoming", "pos": boss_arrive_at})
					continue
				if elite and int(bal.get("elite_cap", 0)) > 0 and _elites_alive() >= int(bal.elite_cap):
					continue  # campaign: at most a few elites at once (critic round 4: 5-7 crowded her arrival)
				_add_enemy(order.id, _spawn_point(), elite)
				if elite:
					_emit({"type": "elite_spawn", "id": order.id, "affix": affix_id(e_pos.size() - 1), "affix2": affix2_id(e_pos.size() - 1)})
				elif enemy_defs[enemy_idx[order.id]].behavior == "boss":
					if boss_spawn_t < 0.0:
						boss_spawn_t = time
					_emit({"type": "boss_spawn", "pos": e_pos[e_pos.size() - 1]})
			_:
				var c := _spawn_point()
				for k in n:
					_add_enemy(order.id, c + Vector2(rng.randf_range(-40, 40), rng.randf_range(-40, 40)))


## Campaign boss entrance: the telegraph counts down, she lands, and a
## shockwave pops every other germ near you (balance.boss_entrance).
## Round 5: the stage boss's death sends a wave out from her that pops every
## germ it reaches (no XP, gold or streak: the stage is over) and clears
## their shots, so the win lands instead of fizzling under a live crowd.
func _update_purge(dt: float) -> void:
	var vp: Dictionary = bal.victory_purge
	if _purge_r == 0.0:
		s_pos.clear(); s_vel.clear(); s_life.clear(); s_dmg.clear()
	_purge_r += float(vp.get("speed", 1400.0)) * dt
	var r2 := _purge_r * _purge_r
	var removed := false
	for i in range(e_pos.size() - 1, -1, -1):
		if e_team[i] != 1 and _tbeh[e_type[i]] != BEH_BOSS and e_pos[i].distance_squared_to(_purge_at) < r2:
			_emit({"type": "kill", "pos": e_pos[i], "color": enemy_defs[e_type[i]].color, "radius": e_rad[i], "elite": e_elite[i] == 1, "gilded": false,
				"uid": e_uid[i], "src": "other", "etype": e_type[i], "quiet": true})
			_remove_enemy(i)
			removed = true
	if removed:
		_rebuild_grid()
	if _purge_r > float(vp.get("radius", 1800.0)):
		_purge_r = -9.0


## Seconds after a signature move's windup until what it threw has landed
## (spore bursts, acid pools, synapse lines); the opening starts after that.
func _sig_resolve_s(sg: Dictionary, ph: int) -> float:
	match str(sg.get("id", "")):
		"spores":
			var n := int((sg.get("count", [3, 4, 5]) as Array)[ph - 1])
			return maxf(0.0, float(sg.get("warm_s", 1.3)) + 0.12 * (n - 1) - float(sg.get("windup_s", 1.0))) + 0.15
		"acid":
			var n := int((sg.get("count", [3, 4, 5]) as Array)[ph - 1])
			return maxf(0.0, float(sg.get("warm_s", 0.9)) + 0.15 * (n - 1) - float(sg.get("windup_s", 1.0))) + 0.15
		"blink":
			return float(sg.get("zap_warm", 1.1)) + 0.15
	return 0.0


func _boss_land_r() -> float:
	for e in enemy_defs:
		if e.behavior == "boss":
			return float(e.get("radius", 60.0)) * 1.4 + p_radius + 30.0
	return 150.0


func _elites_alive() -> int:
	var n := 0
	for i in e_elite.size():
		if e_elite[i] == 1 and e_team[i] == 0:
			n += 1
	return n


func _update_boss_arrival(dt: float) -> void:
	boss_arrive_t -= dt
	var keep := _boss_land_r() + 120.0
	if p_pos.distance_to(boss_arrive_at) < keep:  # her marker slides away from you (critic round 6: snapping you aside was a hidden teleport)
		var away := (boss_arrive_at - p_pos).normalized() if boss_arrive_at != p_pos else Vector2.UP
		boss_arrive_at = boss_arrive_at.lerp(p_pos + away * keep, minf(1.0, dt * 10.0))
	if boss_arrive_t > 0.0:
		return
	boss_arrive_t = -9.0 if dm.is_empty() else -1.0  # landed (never again this run; the daily has one every 3 minutes)
	var id := ""
	for e in enemy_defs:
		if e.behavior == "boss":
			id = str(e.id)
	_add_enemy(id, boss_arrive_at)
	if boss_spawn_t < 0.0:
		boss_spawn_t = time
	var r := float(_entrance.get("clear_radius", 700.0))
	boss_landed_t = time
	_landing_clear = true
	_land_g0 = g_pos.size()
	var br := _boss_land_r()
	if p_pos.distance_to(boss_arrive_at) < br:  # never land on top of you (critic round 5)
		var away := (p_pos - boss_arrive_at).normalized() if p_pos != boss_arrive_at else Vector2.DOWN
		p_pos = boss_arrive_at + away * br
	var prev := _src
	_src = "other"
	for i in e_pos.size():
		if e_team[i] != 1 and _tbeh[e_type[i]] != BEH_BOSS and e_hp[i] > 0.0 and e_pos[i].distance_squared_to(p_pos) < r * r:
			e_cb[i] &= ~CB_SHIELD  # (a Shielded germ's shell doesn't stop her landing)
			_damage(i, 1.0e6, (e_pos[i] - boss_arrive_at).normalized() * 400.0, false)  # (>= 1e5: past armour and resistances)
	_src = prev
	s_pos.clear(); s_vel.clear(); s_life.clear(); s_dmg.clear()
	_emit({"type": "boss_spawn", "pos": boss_arrive_at, "landing": true, "radius": r})


func _add_enemy(id: String, pos: Vector2, elite: bool = false) -> void:
	var t: int = enemy_idx[id]
	var d: Dictionary = enemy_defs[t]
	var hp := float(d.hp)
	if not d.get("fixed_hp", false):
		hp *= _hp_mult() * _pressure(float(bal.territory.get("pressure_hp_per_infected", 0.0)) if terr != null else 0.0)
	else:
		hp *= float(bal.get("difficulty", {}).get("boss_hp_mult", 1.0))  # Virulence ramp
		if def_on and free_mode:
			hp *= 1.0 + float(dcfg.free_boss_hp_growth) * (wave - wave_count)
	hp *= 1.0 + float(stats.get("enemy_hp", 0.0))  # Side Effects (e.g. Gold Rush)
	var r := float(d.radius)
	var spd := float(d.speed) * _v_speed * (1.0 + float(stats.get("enemy_speed", 0.0)))
	if elite:
		var el: Dictionary = data.waves.elites
		hp *= float(el.hp_mult)
		r *= float(el.radius_mult)
		spd *= float(el.speed_mult)
		# Strong builds used to melt elites in ~3 s: they get at least
		# min_life_s of your estimated damage (weak builds are unaffected).
		hp = maxf(hp, player_dps_estimate() * float(el.get("min_life_s", 0.0)))
	elif d.behavior == "boss" and d.has("min_life_s"):
		hp = maxf(hp, player_dps_estimate() * float(bal.get("boss_min_life_s", d.min_life_s)))  # Mother Cell: a real fight even when evolved
	e_rad.append(r)
	e_spd.append(spd)
	e_elite.append(1 if elite else 0)
	e_team.append(0)
	e_life.append(0.0)
	e_slow.append(0.0)
	e_stun.append(0.0)
	e_plague.append(0.0)
	e_gild.append(0)
	e_type.append(t)
	e_uid.append(_next_uid)
	_next_uid += 1
	e_pos.append(pos)
	e_knock.append(Vector2.ZERO)
	e_hp.append(hp)
	e_maxhp.append(hp)
	e_flash.append(0.0)
	e_timer.append(rng.randf_range(0.5, 1.5))
	if d.has("card") and not _meet.has(t):
		_meet[t] = false
	e_phase.append(0)
	e_dir.append(Vector2.ZERO)
	e_hitcd.append(0.0)
	e_affix.append(_roll_affix() if elite else AFFIX_NONE)
	e_atimer.append(rng.randf_range(1.0, 2.0) if elite else 0.0)
	e_aphase.append(0)
	e_adir.append(Vector2.ZERO)
	var fl := 0
	if not _cb_shield.is_empty() and not elite and d.behavior != "boss" and rng.randf() < float(_cb_shield.chance):
		fl |= CB_SHIELD
	var tr := str(trait_cfg.get("id", ""))
	if (tr == "clot" or tr == "puffer") and not elite and _tbeh[t] < BEH_BOSS and time >= float(trait_cfg.get("first_s", 15.0)) and r >= 12.0 and _trait_rng.randf() < float(trait_cfg.get("chance", 0.06)):
		if tr == "clot":
			fl |= CB_CLOT
		else:
			fl |= CB_PUFF
			e_spd[e_spd.size() - 1] *= float(trait_cfg.get("speed_mult", 0.75))
	e_cb.append(fl)
	e_affix2.append(AFFIX_NONE)
	e_atimer2.append(0.0)
	e_hit_t.append(time)
	if _tbeh[t] >= BEH_SAC:
		var n := e_timer.size() - 1
		match _tbeh[t]:
			BEH_SAC:
				e_timer[n] = float(d.hatch_s)
			BEH_BORER:  # comes in under the floor
				e_phase[n] = BORE_UNDER
				e_team[n] = TEAM_HIDDEN
				e_timer[n] = float(d.under_s)
			BEH_MIMIC:
				e_team[n] = TEAM_HIDDEN
				e_timer[n] = float(d.hop_every_s)
			BEH_HOARDER:
				e_timer[n] = 0.0
				e_atimer[n] = float(d.stay_s)
	if elite and cb.has("twin"):
		_twin_affix(e_pos.size() - 1)


func _remove_enemy(i: int) -> void:
	var last := e_pos.size() - 1
	if e_elite[i] == 1:
		_rush.erase(e_uid[i])
	if i == boss_index:  # the HUD and camera read it between steps: never leave it on the germ swapped in
		boss_index = -1
	elif last == boss_index:
		boss_index = i
	if i != last:
		e_type[i] = e_type[last]
		e_uid[i] = e_uid[last]
		e_pos[i] = e_pos[last]
		e_knock[i] = e_knock[last]
		e_hp[i] = e_hp[last]
		e_maxhp[i] = e_maxhp[last]
		e_flash[i] = e_flash[last]
		e_timer[i] = e_timer[last]
		e_phase[i] = e_phase[last]
		e_dir[i] = e_dir[last]
		e_hitcd[i] = e_hitcd[last]
		e_affix[i] = e_affix[last]
		e_atimer[i] = e_atimer[last]
		e_aphase[i] = e_aphase[last]
		e_adir[i] = e_adir[last]
		e_rad[i] = e_rad[last]
		e_spd[i] = e_spd[last]
		e_elite[i] = e_elite[last]
		e_team[i] = e_team[last]
		e_life[i] = e_life[last]
		e_slow[i] = e_slow[last]
		e_stun[i] = e_stun[last]
		e_plague[i] = e_plague[last]
		e_gild[i] = e_gild[last]
		e_cb[i] = e_cb[last]
		e_affix2[i] = e_affix2[last]
		e_atimer2[i] = e_atimer2[last]
		e_hit_t[i] = e_hit_t[last]
	e_cb.resize(last)
	e_affix2.resize(last)
	e_atimer2.resize(last)
	e_hit_t.resize(last)
	e_team.resize(last)
	e_life.resize(last)
	e_slow.resize(last)
	e_stun.resize(last)
	e_plague.resize(last)
	e_gild.resize(last)
	e_rad.resize(last)
	e_spd.resize(last)
	e_elite.resize(last)
	e_type.resize(last)
	e_uid.resize(last)
	e_pos.resize(last)
	e_knock.resize(last)
	e_hp.resize(last)
	e_maxhp.resize(last)
	e_flash.resize(last)
	e_timer.resize(last)
	e_phase.resize(last)
	e_dir.resize(last)
	e_hitcd.resize(last)
	e_affix.resize(last)
	e_atimer.resize(last)
	e_aphase.resize(last)
	e_adir.resize(last)


## Integer grid key: much cheaper to hash than Vector2i.
static func _key(cx: int, cy: int) -> int:
	return (cx + 32768) * 65536 + (cy + 32768)


func _rebuild_grid() -> void:
	_grid.clear()
	for i in e_pos.size():
		var p := e_pos[i]
		var k := (floori(p.x / CELL) + 32768) * 65536 + floori(p.y / CELL) + 32768  # _key() inlined
		var cell: Variant = _grid.get(k)
		if cell == null:
			_grid[k] = [i]
		else:
			cell.append(i)


func _update_enemies(dt: float) -> void:
	var decay := maxf(0.0, 1.0 - float(bal.juice.knockback_decay) * dt)
	var despawn2 := float(bal.perf.despawn_distance) ** 2
	boss_index = -1
	_frame += 1
	_sep_acc = minf(_sep_acc + dt * SEP_PASSES_PER_S, 2.0)
	var sep_pass := _sep_acc >= 0.999
	if sep_pass:
		_sep_acc = maxf(_sep_acc - 1.0, 0.0)
		_sep_phase = (_sep_phase + 1) % SEP_EVERY
	var phase := _sep_phase if sep_pass else -1
	_ally_slot = 0
	_ally_slots = maxi(ally_count, 1)
	_gem_claims.clear()
	leech_n = 0
	_leech_drain = 0.0
	var aggro2 := float(dcfg.get("aggro_radius", 0.0)) ** 2
	var cloaked := ability == "cloak" and ab_t > 0.0
	p_pull = Vector2.ZERO
	var wake := clampf(float(stats.get("wake", 0.0)), 0.0, 0.8)
	var moving := p_vel.length_squared() > 400.0
	var wake_r2 := float(lab_cfg.get("wake_radius", 170.0)) ** 2
	var mill_r := float(ab.get("mill_radius", 80.0))
	var cmd_on := not _cb_cmd.is_empty()
	var cmd_r2 := 0.0
	if cmd_on:
		_cmd_pos.clear()
		for k in e_pos.size():
			if e_elite[k] == 1 and e_team[k] == 0:
				_cmd_pos.append(e_pos[k])
		cmd_r2 = float(_cb_cmd.radius) ** 2
	var regrow := not _cb_regrow.is_empty()
	var marching := not _march.is_empty()
	var walled := rift_state == RIFT_ACTIVE or terr != null or dish_r > 0.0
	for i in e_pos.size():
		var t := e_type[i]
		var beh := _tbeh[t]
		if e_hp[i] <= 0.0:  # popped earlier this step (dash, hazard ...), removed at its end: no last shot
			if beh == BEH_BOSS and e_team[i] == 0:
				boss_index = i
			continue
		if beh == BEH_LEECH and e_phase[i] == 3 and e_team[i] == 0 and _leech_cling(i, dt, cloaked):
			continue
		var pos := e_pos[i]
		var tgt := p_pos
		if cloaked and e_team[i] != 1:
			# Cloak: they lost you; mill around where they last saw you.
			tgt = core_pos if def_on else cloak_pos + Vector2.from_angle(float(e_uid[i]) * 2.39996 + time * 0.7) * mill_r
		elif def_on and (p_down > 0.0 or pos.distance_squared_to(p_pos) > aggro2):
			tgt = core_pos  # march on the nucleus unless the player is close
		var to_p := tgt - pos
		var dist2 := to_p.length_squared()
		var dist := sqrt(dist2)
		var dir := to_p / dist if dist > 0.001 else Vector2.ZERO
		var spd := e_spd[i]
		var vel := Vector2.ZERO
		if e_team[i] == 1:
			_ally_snap = Vector2.INF
			vel = _ally_velocity(i, t, beh, pos, to_p, dist, dt)
			if _ally_snap != Vector2.INF:
				pos = _ally_snap
				vel = Vector2.ZERO
			beh = BEH_CHASE  # never treated as a boss below
		else:
			if decoy_t > 0.0 and beh != BEH_BOSS and e_elite[i] == 0 and pos.distance_squared_to(decoy_pos) < float(bal.player.decoy_radius) ** 2:
				dir = (decoy_pos - pos).normalized()
			if terr != null and terr.is_owned(pos):
				spd *= 1.0 - float(bal.territory.enemy_slow)
			if wake > 0.0 and moving:  # Lab: Wake slows germs behind you
				var off := pos - p_pos
				if off.dot(p_vel) < 0.0 and off.length_squared() < wake_r2:
					spd *= 1.0 - wake
			if e_slow[i] > 0.0:  # Nucleus fever towers, or Interferon Mines (only these set it)
				e_slow[i] -= dt
				spd *= 1.0 - (float(dcfg.fever_slow) if def_on else _mine_slow)
			if final_minute:
				spd *= final_speed
			spd *= sym_enemy_speed  # Symptoms: Fever, Bloom
			if cmd_on and e_elite[i] == 0 and beh != BEH_BOSS:  # Commander: elites rally the germs near them
				var near := false
				for cp in _cmd_pos:
					if pos.distance_squared_to(cp) < cmd_r2:
						near = true
						break
				if near:
					e_cb[i] |= CB_CMD
					spd *= float(_cb_cmd.speed_mult)
				else:
					e_cb[i] &= ~CB_CMD
			if (e_elite[i] == 1 or beh == BEH_BOSS) and e_uid[i] != rift_uid:
				# Elites and bosses hunt you down: far away they close in fast,
				# so keeping your distance isn't a free win.
				var hr := float(boss_def.get("hunt_range", 520.0)) if beh == BEH_BOSS else float(elite_cfg.get("hunt_range", 420.0))
				if dist > hr and not cloaked:
					spd *= float(boss_def.get("hunt_mult", 2.4)) if beh == BEH_BOSS else float(elite_cfg.get("hunt_mult", 2.0))
			vel = dir * spd
			if e_stun[i] > 0.0:  # Clutch Claim: stunned germs stand still and don't attack
				e_stun[i] -= dt
				vel = Vector2.ZERO
			elif marching and _march.has(e_uid[i]):  # a daily set piece keeps its shape
				vel = _march_velocity(i, pos)
			elif not rush_cfg.is_empty() and e_elite[i] == 1 and _elite_rush(i, pos, dir, dist, cloaked, dt):
				vel = _rush_vel
			else:
				if beh != BEH_CHASE:
					vel = _special_behavior(i, t, beh, pos, dir, dist, spd, vel, dt)
				if e_affix[i] != AFFIX_NONE and not cloaked:
					vel = _elite_affix(i, pos, dir, dist, vel, dt)
				if e_affix2[i] != AFFIX_NONE and not cloaked:  # Twin affixes
					vel = _elite_affix(i, pos, dir, dist, vel, dt, 1)
				if e_cb[i] & (CB_WORM | CB_LINK):
					vel = _trait_velocity(i, pos, vel, spd)
			if regrow and beh != BEH_BOSS and e_hp[i] > 0.0 and e_hp[i] < e_maxhp[i] and time - e_hit_t[i] > float(_cb_regrow.delay_s):
				e_hp[i] = minf(e_maxhp[i], e_hp[i] + e_maxhp[i] * float(_cb_regrow.rate) * dt)  # Regrowth
		# Soft separation so swarms read as a crowd, not one blob. Each enemy
		# resolves overlaps every SEP_EVERY passes, with a matching push strength.
		var sep := Vector2.ZERO
		if i % SEP_EVERY == phase:
			var ri := e_rad[i]
			var cx := floori(pos.x / CELL)
			var cy := floori(pos.y / CELL)
			var found := 0
			# All 9 cells: a 2x2 search was ~20% faster but let crowds clump,
			# which made Classic much easier (bot win 33% -> 54%).
			var corner := (cx + 32767) * 65536 + cy + 32767  # _key() of the first of the 9, inlined (W8)
			for k in CELLS_9:
				var cell: Variant = _grid.get(corner + k)
				if cell == null:
					continue
				for j: int in cell:
					if j == i:
						continue
					var off := pos - e_pos[j]
					var md := ri + e_rad[j]
					var d2 := off.length_squared()
					if d2 < md * md and d2 > 0.0001:
						var dd := sqrt(d2)
						sep += off / dd * (md - dd) * (0.5 * SEP_EVERY)
						found += 1
						if found >= 6:
							break
				if found >= 6:
					break
		var kn := e_knock[i]
		if kn != Vector2.ZERO:
			pos += (vel + kn) * dt
			e_knock[i] = kn * decay if kn.length_squared() > 1.0 else Vector2.ZERO
		else:
			pos += vel * dt
		if sep != Vector2.ZERO:
			pos += sep.limit_length(12.0)
		if flow != Vector2.ZERO and beh != BEH_BOSS:
			pos += flow * _flow_germ * dt  # germs swim against the current better than you do
		if dist2 > despawn2 and beh != BEH_BOSS and not def_on:
			pos = _spawn_point() if e_team[i] != 1 else p_pos + to_p.normalized() * -60.0
		if walled:
			pos = _in_dish(pos, e_rad[i])
		if def_on:
			# Germs crowd the nucleus membrane instead of walking into it.
			var oc := pos - core_pos
			var mr := core_r + e_rad[i]
			if oc.length_squared() < mr * mr:
				pos = core_pos + (oc.normalized() if oc != Vector2.ZERO else Vector2.RIGHT) * mr
		if beh >= BEH_SAC and (beh == BEH_SAC or (beh == BEH_MIMIC and e_team[i] == TEAM_HIDDEN and vel == Vector2.ZERO)):
			pos = e_pos[i]  # rooted: nothing shoves it
			e_knock[i] = Vector2.ZERO
		e_pos[i] = pos
		if e_flash[i] > 0.0:
			e_flash[i] -= dt
		if e_hitcd[i] > 0.0:
			e_hitcd[i] -= dt
	_leech_feed(dt)


## Non-chase behaviours (ranged, dash, boss). Returns the velocity to use.
func _special_behavior(i: int, t: int, beh: int, pos: Vector2, dir: Vector2, dist: float, spd: float, vel: Vector2, dt: float) -> Vector2:
	var d: Dictionary = enemy_defs[t]
	match beh:
		BEH_RANGED:
			var keep := float(d.keep_distance)
			if dist < keep - 30.0:
				vel = -dir * spd * 0.7
			elif dist < keep + 30.0:
				vel = dir.orthogonal() * spd * 0.5
			e_timer[i] -= dt
			if e_timer[i] <= 0.0 and dist < keep + 220.0:
				e_timer[i] = float(d.fire_cooldown)
				_enemy_shot(pos, dir, float(d.shot_speed), float(d.shot_damage))
		BEH_DASH:
			e_timer[i] -= dt
			match e_phase[i]:
				0:
					if dist < float(d.dash_range) and e_timer[i] <= 0.0:
						e_phase[i] = 1
						e_timer[i] = float(d.windup_s)
						e_dir[i] = dir
				1:
					vel = Vector2.ZERO
					if e_timer[i] <= 0.0:
						e_phase[i] = 2
						e_timer[i] = float(d.dash_s)
				2:
					vel = e_dir[i] * float(d.dash_speed)
					if e_timer[i] <= 0.0:
						e_phase[i] = 0
						e_timer[i] = float(d.dash_cooldown_s)
		BEH_LEECH:
			e_timer[i] -= dt
			match e_phase[i]:
				0:
					if dist < float(d.dash_range) and e_timer[i] <= 0.0 and leech_n < int(d.cling_max):
						e_phase[i] = 1
						e_timer[i] = float(d.windup_s)
						e_dir[i] = (p_pos + p_vel * float(d.lead_s) - pos).normalized()  # where you are going: turn, and it misses
				1:
					vel = Vector2.ZERO
					if e_timer[i] <= 0.0:
						e_phase[i] = 2
						e_timer[i] = float(d.dash_s)
				2:
					vel = e_dir[i] * float(d.dash_speed)
					var reach := p_radius + e_rad[i] + 8.0
					if e_timer[i] <= 0.0:
						e_phase[i] = 0
						e_timer[i] = float(d.dash_cooldown_s)
					elif p_dash_t <= 0.0 and p_down <= 0.0 and leech_n < int(d.cling_max) and pos.distance_squared_to(p_pos) < reach * reach:
						e_phase[i] = 3
						e_timer[i] = float(d.cling_s)
						e_dir[i] = (pos - p_pos).normalized() if pos != p_pos else -e_dir[i]
						leech_n += 1
						vel = Vector2.ZERO
						_emit({"type": "leech_on", "pos": pos, "n": leech_n})
		BEH_SAC:
			vel = Vector2.ZERO
			e_timer[i] -= dt
			e_rad[i] = float(d.radius) * lerpf(1.0, float(d.swell), clampf(1.0 - e_timer[i] / float(d.hatch_s), 0.0, 1.0))
			if e_timer[i] <= 0.0:  # too late: _process_dead lets them out
				e_phase[i] = 4
				e_hp[i] = 0.0
				_dead[i] = true
		BEH_BORER:
			vel = _borer(i, d, pos, dist, dir, spd, dt)
		BEH_MIMIC:
			vel = _mimic(i, d, pos, dist, dir, spd, dt)
		BEH_HOARDER:
			vel = _hoarder(i, d, pos, dist, dir, spd, dt)
		BEH_BOSS:
			boss_index = i
			e_timer[i] -= dt
			if e_timer[i] <= 0.0 and boss_phase < 3 and boss_sig != 3:  # (not while dazed: critic round 8)
				e_timer[i] = float(d.burst_cooldown_s)
				var n := int(d.burst_count)
				var a0 := rng.randf() * TAU
				for k in n:
					var a := a0 + TAU * k / n
					_enemy_shot(pos, Vector2(cos(a), sin(a)), float(d.shot_speed), float(d.shot_damage))
			if e_uid[i] != rift_uid and d.has("phase_at"):
				vel = _boss_threat(i, d, pos, dir, dist, vel, dt)
			if not _cb_daughter.is_empty() and not daughter_spawned and e_uid[i] != rift_uid and e_hp[i] <= e_maxhp[i] * float(_cb_daughter.at):
				_spawn_daughter(i)
	return vel


func _enemy_shot(pos: Vector2, dir: Vector2, speed: float, dmg: float) -> void:
	if s_pos.size() >= int(bal.perf.max_enemy_shots):
		return
	s_pos.append(pos)
	s_vel.append(dir * speed * _v_shot)
	s_life.append(4.0)
	s_dmg.append(dmg)


## `flash` false for damage-over-time ticks (plague), so infected germs show
## their tint instead of flashing white ten times a second.
func _damage(i: int, amount: float, knock: Vector2, show: bool = true, flash: bool = true) -> void:
	if e_hp[i] <= 0.0:
		return
	if e_cb[i] & CB_SHIELD and amount < 1.0e5 and e_team[i] == 0:  # Shielded: the bubble takes this hit
		e_cb[i] &= ~CB_SHIELD
		shields_popped += 1
		e_flash[i] = float(bal.juice.flash_s)
		_emit({"type": "shield_pop", "pos": e_pos[i], "radius": e_rad[i]})
		return
	if _army_on:
		_src = "army"  # its weapons ran the player's code, which named the weapon
	e_hit_t[i] = time
	if i == boss_index and not dm.is_empty() and GROWN_SRC.has(_src):
		amount /= _daily_growth("hp_per_min")  # the daily's germs grow every minute, its bosses don't: what those germs' health pays for mustn't one-shot her
	var d: Dictionary = enemy_defs[e_type[i]]
	if e_phase[i] >= 1 and amount < 1.0e5 and _tbeh[e_type[i]] == BEH_LEECH and e_team[i] == 0:
		amount *= 1.0 - float(d.cling_armor)  # leaping or holding on: dodge it or shake it off, the weapons won't do it for you
	if p_on_land:
		amount *= 1.0 + float(bal.territory.player_damage_bonus)
	if ally_count > 0:
		amount *= 1.0 + float(stats.get("hive", 0.0)) * ally_count
	if outbreak_t > 0.0:
		amount *= float(bal.outbreak.damage_mult)
	if cheat_dmg != 1.0 and e_team[i] == 0:
		amount *= cheat_dmg
	if amount < 1.0e5 and e_team[i] == 0 and _src != "allies" and _src != "towers" and _src != "army":
		amount *= skill_damage_mult()  # Perfect Dodge buff, streak buffs
	if amount < 1.0e5 and e_team[i] == 0:
		if boss_sig == 3 and i == boss_index:  # round 8: she's open after her signature move
			amount *= float(_boss_fight.get("stagger_dmg_mult", 1.0))
		if not _rush.is_empty() and rush_phase(i) == RUSH_TIRED:
			amount *= float(_rush[e_uid[i]].cfg.tired_dmg_mult)
		if e_cb[i] & CB_CMD:  # Commander: armoured by a nearby elite
			amount *= 1.0 - float(_cb_cmd.armor)
		if not resist.is_empty() and resist.has(_src):  # Resistance: adapted to this weapon
			amount *= 1.0 - float(resist[_src])
	var crit := false
	if amount < 1.0e5 and e_team[i] == 0:
		var ed := float(stats.get("elite_damage", 0.0))  # Lab: Precision
		if ed > 0.0 and (e_elite[i] == 1 or d.behavior == "boss" or e_uid[i] == rift_uid):
			amount *= 1.0 + ed
		if ambush_t > 0.0 and not _ambushed.has(e_uid[i]):  # Cloak: ambush
			_ambushed[e_uid[i]] = true
			amount *= float(ab.get("ambush_mult", 2.0))
		var sv := float(stats.get("streak_dmg", 0.0))  # Lab: Streak Venom
		if sv > 0.0 and streak > 0:
			amount *= 1.0 + sv * (streak_tier(streak) + 1)
		if momentum > 0.0:  # Lab: Momentum
			amount *= 1.0 + float(stats.get("momentum", 0.0)) * momentum
		var cc := float(stats.get("crit", 0.0))  # Lab: Toxic Burst
		if cc > 0.0 and _src != "allies" and _src != "army" and rng.randf() < cc:
			amount *= float(lab_cfg.get("crit_mult", 2.0))
			crit = true
			crits += 1
	var eff := minf(amount, e_hp[i])  # effective damage (no overkill)
	if e_hp[i] > 0.0 and e_hp[i] <= amount and e_team[i] == 0:
		kills_by[_src] = int(kills_by.get(_src, 0)) + 1  # the killing blow (WD D1: per-weapon kills)
		if _src == "army":
			army_kills += 1
	e_hp[i] -= amount
	var ok := float(stats.get("overkill", 0.0))  # Lab: Overkill splashes the excess on
	if ok > 0.0 and e_hp[i] <= 0.0 and amount < 1.0e5 and _src != "overkill" and amount > eff and e_team[i] == 0:
		var j := _nearest_enemy(e_pos[i], float(lab_cfg.get("overkill_radius", 160.0)), {e_uid[i]: true})
		if j >= 0:
			var prev := _src
			_src = "overkill"
			_damage(j, (amount - eff) * minf(ok, 1.0), Vector2.ZERO)
			_src = prev
	damage_dealt += eff
	damage_by[_src] = float(damage_by.get(_src, 0.0)) + eff
	if amount > biggest_hit and amount < 1.0e5:  # 1e6 = instant kills (bomb, revive)
		biggest_hit = amount
		biggest_src = _src
	if _src == "allies":
		ally_damage += eff
	if flash:
		e_flash[i] = float(bal.juice.flash_s)
	var resist := float(d.get("knock_resist", 0.0))
	if e_elite[i] == 1:
		resist = maxf(resist, float(data.waves.elites.knock_resist))
	if _v_resist > 0.0 and e_team[i] == 0:
		resist = maxf(resist, minf(resist + _v_resist, 0.95))
	e_knock[i] += knock * (1.0 - resist)
	if show:
		_emit({"type": "hit", "pos": e_pos[i], "amount": amount, "uid": e_uid[i], "frac": amount / maxf(e_maxhp[i], 1.0), "crit": crit, "dir": knock.normalized(), "src": _src, "big": e_elite[i] == 1 or _tbeh[e_type[i]] == BEH_BOSS})
	if e_hp[i] <= 0.0:
		_dead[i] = true


## Weapons focus big threats: the nearest elite or boss in range, else the
## nearest enemy.
func _priority_target(from: Vector2, max_range: float) -> int:
	var best := -1
	var best_d := max_range * max_range
	for i in e_pos.size():
		if e_hp[i] <= 0.0 or e_team[i] != 0 or (e_elite[i] == 0 and _tbeh[e_type[i]] != BEH_BOSS):
			continue
		var d2 := e_pos[i].distance_squared_to(from)
		if d2 < best_d:
			best_d = d2
			best = i
	return best if best >= 0 else _nearest_enemy(from, max_range)


func _nearest_enemy(from: Vector2, max_range: float, exclude: Dictionary = {}) -> int:
	var best := -1
	var best_d := max_range * max_range
	for i in e_pos.size():
		if e_hp[i] <= 0.0 or e_team[i] != 0 or exclude.has(e_uid[i]):
			continue
		var d2 := e_pos[i].distance_squared_to(from)
		if d2 < best_d:
			best_d = d2
			best = i
	return best


func _update_weapons(dt: float) -> void:
	orbit_points.clear()
	dt *= _frenzy_speed()  # Outbreak: weapons recharge (and orbit) faster
	var tw0 := Prof.t()  # per-weapon section timers (benchmark only; one bool check when off)
	var prev := ""
	for id in wstats:
		if Prof.on:
			if prev != "":
				Prof.add("w." + prev, tw0)
			tw0 = Prof.t()
			prev = id
		var w: Dictionary = wstats[id]
		_src = id
		match id:
			"bolt":
				cooldowns[id] -= dt
				if cooldowns[id] > 0.0:
					continue
				var tgt := _priority_target(p_pos, w.range)
				if tgt < 0:
					cooldowns[id] = 0.0
					continue
				cooldowns[id] = w.cooldown
				var base := (e_pos[tgt] - p_pos).normalized()
				var n := int(w.count)
				var rim := p_radius * float(bal.get("bolt_rim", 0.0))  # bolts appear at the membrane, not inside the cell
				for k in n:
					var ang := deg_to_rad(11.0) * (k - (n - 1) / 2.0)
					var dir := base.rotated(ang)
					_spawn_bullet(dir * w.speed, w, p_pos + dir * rim)
				_emit({"type": "shoot"})
			"orbit":
				orbit_angle = fmod(orbit_angle + w.spin * dt, TAU)
				orbit_size = w.size
				var n := int(w.count)
				for k in n:
					var a := orbit_angle + TAU * k / n
					var c: Vector2 = p_pos + Vector2(cos(a), sin(a)) * w.orbit_radius
					orbit_points.append(c)
					if w.get("blocks_shots", 0.0) > 0.0:
						_block_shots(c, w.size)
					for i: int in query(c, w.size):
						if e_hitcd[i] <= 0.0 and e_hp[i] > 0.0:
							e_hitcd[i] = w.hit_interval
							_damage(i, w.damage, (e_pos[i] - p_pos).normalized() * w.knockback)
							if w.has("heal_on_hit"):
								p_hp = minf(p_max_hp, p_hp + w.heal_on_hit)
			"nova":
				if _nova_echo > 0.0:
					_nova_echo -= dt
					if _nova_echo <= 0.0:
						_fire_nova(w, Vector2.INF, 2)
				cooldowns[id] -= dt
				if cooldowns[id] > 0.0:
					continue
				cooldowns[id] = w.cooldown
				_fire_nova(w)
				if w.get("pulses", 1.0) > 1.0:
					_nova_echo = 0.3
			"chain":
				cooldowns[id] -= dt
				if cooldowns[id] > 0.0:
					continue
				var tgt := _priority_target(p_pos, w.range)
				if tgt < 0:
					cooldowns[id] = 0.0
					continue
				cooldowns[id] = w.cooldown
				_fire_chain(p_pos, tgt, w, evolved.has(id))
			"ray":  # crazygamesv2 V7: Complement Ray (the clone doesn't get its own)
				if _cloning:
					continue
				if ray_charge >= 0.0:
					ray_charge -= dt
					if ray_charge < 0.0:
						_fire_ray(w)
						cooldowns[id] = w.cooldown
					continue
				cooldowns[id] -= dt
				if cooldowns[id] > 0.0:
					continue
				var tgt := _priority_target(p_pos, float(w.range))
				if tgt < 0:
					cooldowns[id] = 0.0
					continue
				ray_dir = (e_pos[tgt] - p_pos).normalized()
				ray_charge = float(w.charge_s)
				_emit({"type": "ray_charge", "dir": ray_dir, "t": ray_charge})
			"tcells":  # crazygamesv2 V6: Killer T-Cells (the clone doesn't get its own)
				if not _cloning:
					_update_tcells(w, dt)
			"mines":  # crazygamesv2 V5: Interferon Mines
				if not _cloning:  # one shared list of mines: the clone only drops into it (B-016: they aged twice as fast)
					_update_mines(w, dt)
				cooldowns[id] -= dt
				if cooldowns[id] > 0.0:
					continue
				cooldowns[id] = w.cooldown
				if mine_pos.size() >= int(w.count):  # full: the oldest mine makes room
					mine_pos.remove_at(0)
					mine_t.remove_at(0)
				mine_pos.append(p_pos)
				mine_t.append(0.0)
				_emit({"type": "mine_drop", "pos": p_pos})
			"lash":  # crazygamesv2 V4: Phago Lash (a melee sweep toward the nearest threat)
				if _lash_echo > 0.0:
					_lash_echo -= dt
					if _lash_echo <= 0.0:
						_fire_lash(w, _lash_dir, 2)
				cooldowns[id] -= dt
				if cooldowns[id] > 0.0:
					continue
				var tgt := _priority_target(p_pos, float(w.range) + 30.0)
				if tgt < 0:
					cooldowns[id] = 0.0
					continue
				cooldowns[id] = w.cooldown
				_lash_dir = (e_pos[tgt] - p_pos).normalized()
				_fire_lash(w, _lash_dir)
				if float(w.get("bites", 1.0)) > 1.0:
					_lash_echo = 0.16
	if Prof.on and prev != "":
		Prof.add("w." + prev, tw0)


## Chain lightning from `from`, starting at enemy `tgt` (player or Spark Coil).
func _fire_chain(from: Vector2, tgt: int, w: Dictionary, evo: bool) -> void:
	var hit := {}
	var cur := tgt
	for f in int(w.get("forks", 1.0)):
		if f > 0:
			cur = _nearest_enemy(from, w.range, hit)
			if cur < 0:
				break
		var pts := PackedVector2Array([from])
		var uids := PackedInt32Array()  # presentation: S4 makes the germs it hit crackle
		for k in int(w.jumps) + 1:
			hit[e_uid[cur]] = true
			pts.append(e_pos[cur])
			uids.append(e_uid[cur])
			_damage(cur, w.damage, Vector2.ZERO)
			cur = _nearest_enemy(e_pos[cur], w.jump_range, hit)
			if cur < 0:
				break
		_emit({"type": "chain", "points": pts, "evolved": evo, "uids": uids, "fork": f})


## Antibodies destroy enemy shots that touch them (counter to Spitters).
func _block_shots(c: Vector2, size: float) -> void:
	var r := size + 8.0
	var r2 := r * r
	var i := s_pos.size() - 1
	while i >= 0:
		if s_pos[i].distance_squared_to(c) < r2:
			_emit({"type": "shot_blocked", "pos": s_pos[i]})
			var last := s_pos.size() - 1
			s_pos[i] = s_pos[last]
			s_vel[i] = s_vel[last]
			s_life[i] = s_life[last]
			s_dmg[i] = s_dmg[last]
			s_pos.resize(last)
			s_vel.resize(last)
			s_life.resize(last)
			s_dmg.resize(last)
		i -= 1


## `pulse` (presentation only): 2 = Fever Spike's echo, so the view and the
## sound can make the second hit read as a second hit.
func _fire_nova(w: Dictionary, from: Vector2 = Vector2.INF, pulse: int = 1) -> void:
	var tower := from != Vector2.INF
	var c := from if tower else p_pos
	var slow := float(w.get("slow_s", 0.0))
	for i: int in query(c, w.area):
		_damage(i, w.damage, (e_pos[i] - c).normalized() * w.knockback)
		if slow > 0.0:
			e_slow[i] = maxf(e_slow[i], slow)
	_emit({"type": "nova", "pos": c, "radius": w.area, "tower": tower, "weapon": true, "pulse": pulse,
		"pulses": int(w.get("pulses", 1.0))})


## Complement Ray: a beam from you along ray_dir, `range` long and `width`
## wide, hitting every germ it touches (Membrane Attack: `beams` in a fan).
func _fire_ray(w: Dictionary) -> void:
	var reach := float(w.range)
	var half_w := float(w.width) * 0.5
	var n := int(w.get("beams", 1.0))
	var spread := deg_to_rad(float(w.get("fan_deg", 18.0)))
	var hit := {}
	for b in n:
		var dir := ray_dir.rotated(spread * (b - (n - 1) / 2.0))
		var mid := p_pos + dir * reach * 0.5
		for i: int in query(mid, reach * 0.5 + half_w + 40.0):
			if hit.has(i):
				continue
			var rel := e_pos[i] - p_pos
			var along := rel.dot(dir)
			if along < 0.0 or along > reach:
				continue
			if absf(rel.cross(dir)) > half_w + e_rad[i]:
				continue
			hit[i] = true
			_damage(i, w.damage, dir * w.knockback)
		_emit({"type": "ray", "from": p_pos, "dir": dir, "len": reach, "width": half_w * 2.0, "evolved": evolved.has("ray")})


## Killer T-Cells: `count` helpers hover around you; each, when its cooldown
## is up, darts at the strongest germ in `range` (elites first), hurting what
## it touches (T-Cell Squadron: up to `pierce` + 1 germs), then flies back.
func _update_tcells(w: Dictionary, dt: float) -> void:
	var n := int(w.count)
	while tc_pos.size() < n:
		tc_pos.append(p_pos)
		tc_state.append(0)
		tc_t.append(0.3 * tc_pos.size())
		tc_tgt.append(p_pos)
		tc_hit.append([])
	while tc_pos.size() > n:
		tc_pos.resize(n)
		tc_state.resize(n)
		tc_t.resize(n)
		tc_tgt.resize(n)
		tc_hit.resize(n)
	var spd := float(w.speed)
	var size := float(w.size)
	var pierce := int(w.get("pierce", 0.0))
	for k in n:
		var home := p_pos + Vector2.from_angle(time * 1.7 + TAU * k / n) * 56.0
		match tc_state[k]:
			0:
				tc_pos[k] = tc_pos[k].move_toward(home, maxf(600.0, tc_pos[k].distance_to(home) * 8.0) * dt)
				tc_t[k] -= dt
				if tc_t[k] <= 0.0:
					var tgt := _priority_target(p_pos, float(w.range))
					if tgt < 0:
						tc_t[k] = 0.1
						continue
					var dir := (e_pos[tgt] - tc_pos[k]).normalized()
					tc_tgt[k] = e_pos[tgt] + dir * 50.0  # fly through, not up to it
					tc_state[k] = 1
					(tc_hit[k] as Array).clear()
					_emit({"type": "tcell_dart", "pos": tc_pos[k]})
			1:
				var step := spd * dt
				var to := tc_tgt[k] - tc_pos[k]
				var done := to.length() <= step
				tc_pos[k] = tc_tgt[k] if done else tc_pos[k] + to.normalized() * step
				var hits: Array = tc_hit[k]
				for i: int in query(tc_pos[k], size):
					if hits.has(e_uid[i]):
						continue
					hits.append(e_uid[i])
					_damage(i, w.damage, to.normalized() * w.knockback)
					_emit({"type": "tcell_hit", "pos": e_pos[i] if i < e_pos.size() else tc_pos[k], "evolved": evolved.has("tcells")})
					if hits.size() > pierce:
						done = true
						break
				if done:
					tc_state[k] = 2
			2:
				tc_pos[k] = tc_pos[k].move_toward(home, spd * 0.8 * dt)
				if tc_pos[k].distance_squared_to(home) < 400.0:
					tc_state[k] = 0
					tc_t[k] = float(w.cooldown)


## Ages the mines; an armed mine touched by a hostile bursts (damage + shove
## in `area`). Cytokine Field (`chain`): a burst sets off every mine it covers.
func _update_mines(w: Dictionary, dt: float) -> void:
	var arm := float(w.get("arm_s", 0.5))
	var life := float(w.life)
	var trig := float(w.trigger)
	for j in mine_t.size():
		mine_t[j] += dt  # (once a step: the loop below starts over after a burst)
	var k := 0
	while k < mine_pos.size():
		if mine_t[k] >= life:
			mine_pos.remove_at(k)
			mine_t.remove_at(k)
			continue
		if mine_t[k] >= arm and not query(mine_pos[k], trig).is_empty():
			_mine_burst(w, k)
			k = 0  # the list changed (chains can remove several)
			continue
		k += 1


func _mine_burst(w: Dictionary, k: int) -> void:
	var at := mine_pos[k]
	mine_pos.remove_at(k)
	mine_t.remove_at(k)
	var area := float(w.area)
	var slow_s := float(w.get("slow_s", 0.0))
	_mine_slow = float(w.get("slow", 0.0))
	for i: int in query(at, area):
		_damage(i, w.damage, (e_pos[i] - at).normalized() * w.knockback)
		if slow_s > 0.0 and i < e_slow.size():
			e_slow[i] = maxf(e_slow[i], slow_s)  # interferon: germs caught in a burst crawl for a moment
	_emit({"type": "mine_boom", "pos": at, "radius": area, "evolved": evolved.has("mines")})
	if float(w.get("chain", 0.0)) > 0.0:
		var j := 0
		while j < mine_pos.size():
			if mine_pos[j].distance_squared_to(at) <= area * area:
				_mine_burst(w, j)
				j = 0
				continue
			j += 1


## Phago Lash: every germ within `range` and inside the `arc` (degrees,
## 360+ = all around) facing `dir` takes the hit and is shoved away.
func _fire_lash(w: Dictionary, dir: Vector2, bite: int = 1) -> void:
	var arc := float(w.arc)
	var half := deg_to_rad(minf(arc, 360.0)) * 0.5
	var reach := float(w.range)
	for i: int in query(p_pos, reach):
		var to := e_pos[i] - p_pos
		if arc < 360.0 and to.length_squared() > 1.0 and absf(dir.angle_to(to)) > half:
			continue
		_damage(i, w.damage, to.normalized() * w.knockback)
	_emit({"type": "lash", "pos": p_pos, "dir": dir, "arc": arc, "range": reach, "bite": bite, "evolved": evolved.has("lash")})


func _spawn_bullet(vel: Vector2, w: Dictionary, from: Vector2 = Vector2.INF) -> void:
	if b_pos.size() >= int(bal.perf.max_projectiles):
		return
	b_pos.append(p_pos if from == Vector2.INF else from)
	b_vel.append(vel)
	b_dmg.append(w.damage)
	b_pierce.append(int(w.pierce))
	b_life.append(w.range / w.speed + 0.15)
	b_rad.append(w.size)
	b_knock.append(w.knockback)
	b_hits.append({})
	b_ally.append(4 if _army_on else 0)


func _remove_bullet(i: int) -> void:
	var last := b_pos.size() - 1
	if i != last:
		b_pos[i] = b_pos[last]
		b_vel[i] = b_vel[last]
		b_dmg[i] = b_dmg[last]
		b_pierce[i] = b_pierce[last]
		b_life[i] = b_life[last]
		b_rad[i] = b_rad[last]
		b_knock[i] = b_knock[last]
		b_hits[i] = b_hits[last]
		b_ally[i] = b_ally[last]
	b_pos.resize(last)
	b_vel.resize(last)
	b_dmg.resize(last)
	b_pierce.resize(last)
	b_life.resize(last)
	b_rad.resize(last)
	b_knock.resize(last)
	b_hits.resize(last)
	b_ally.resize(last)


func _update_bullets(dt: float) -> void:
	var i := 0
	while i < b_pos.size():
		b_pos[i] = b_pos[i] + b_vel[i] * dt
		b_life[i] -= dt
		var gone := b_life[i] <= 0.0
		if not gone:
			gone = _bullet_hits(i)
		if gone:
			_remove_bullet(i)
		else:
			i += 1


## One bullet against the germs it overlaps. Same cells, order and checks as
## query() (so runs stay identical), without building a result array for
## every bullet every frame (perf, 2026-11-14). Damage doesn't move germs or
## change the grid until the next step, so hitting while scanning is safe.
## Returns true when the bullet is used up.
func _bullet_hits(i: int) -> bool:
	var center := b_pos[i]
	var radius := b_rad[i]
	var hits: Dictionary = b_hits[i]
	var r := radius + _max_er
	var x0 := floori((center.x - r) / CELL)
	var x1 := floori((center.x + r) / CELL)
	var y0 := floori((center.y - r) / CELL)
	var y1 := floori((center.y + r) / CELL)
	for cx in range(x0, x1 + 1):
		var kx := (cx + 32768) * 65536 + 32768  # _key() inlined (W8: ~1000 calls a frame late game)
		for cy in range(y0, y1 + 1):
			var cell: Variant = _grid.get(kx + cy)
			if cell == null:
				continue
			for j: int in cell:
				if e_team[j] != 0:
					continue
				var rr := radius + e_rad[j]
				if e_pos[j].distance_squared_to(center) > rr * rr:
					continue
				if e_hp[j] <= 0.0 or hits.has(e_uid[j]):
					continue
				hits[e_uid[j]] = true
				_src = BULLET_SRC[b_ally[i]]
				_damage(j, b_dmg[i], b_vel[i].normalized() * b_knock[i])
				_src = "other"
				if b_pierce[i] <= 0:
					return true
				b_pierce[i] -= 1
	return false


func _update_enemy_shots(dt: float) -> void:
	var i := 0
	var hit_r := p_radius + 6.0
	while i < s_pos.size():
		s_pos[i] = s_pos[i] + s_vel[i] * dt
		s_life[i] -= dt
		var gone := s_life[i] <= 0.0
		if not gone and p_down <= 0.0 and s_pos[i].distance_squared_to(p_pos) < hit_r * hit_r:
			gone = true
			if p_iframes <= 0.0:
				_hurt(s_dmg[i], "shot", s_pos[i])
		elif not gone and def_on and s_pos[i].distance_squared_to(core_pos) < core_r * core_r:
			gone = true
			_hurt_core(s_dmg[i] * float(dcfg.core_shot_mult) * _dmg_mult())
		if gone:
			var last := s_pos.size() - 1
			s_pos[i] = s_pos[last]
			s_vel[i] = s_vel[last]
			s_life[i] = s_life[last]
			s_dmg[i] = s_dmg[last]
			s_pos.resize(last)
			s_vel.resize(last)
			s_life.resize(last)
			s_dmg.resize(last)
		else:
			i += 1


func _process_dead() -> void:
	if _dead.is_empty():
		return
	var idx: Array = _dead.keys()
	idx.sort()
	idx.reverse()
	_dead = {}
	var bursts := []  # Volatile explosions from germs the dash killed
	var spreads := []  # plague jumps from infected germs that died
	var lysis := float(stats.get("lysis", 0.0))
	var feed := float(stats.get("feed", 0.0))
	var refuel := float(stats.get("refuel", 0.0))
	var lysed := []  # Lab: Lysis bursts [pos, damage]
	for i: int in idx:
		var d: Dictionary = enemy_defs[e_type[i]]
		var pos := e_pos[i]
		var elite := e_elite[i] == 1
		var held := items != null and items.held.has(e_uid[i])  # inside the gumball: its XP and its small ones stay in there
		if e_team[i] == 1:
			ally_count -= 1
			_emit({"type": "ally_lost", "pos": pos})
			_remove_enemy(i)
			continue
		if e_uid[i] == rift_uid:
			_rift_boss_dead = true
			rift_uid = -1
			_emit({"type": "kill", "pos": pos, "color": bal.rift.boss.color, "radius": e_rad[i], "elite": true, "gilded": false, "uid": e_uid[i]})
			_emit({"type": "rift_boss_killed", "pos": pos})
			_remove_enemy(i)
			continue
		if e_phase[i] == 4 and _tbeh[e_type[i]] == BEH_SAC:  # an Egg Sac nobody popped: no kill, no XP, ten fast germs
			sacs_hatched += 1
			var from_r := e_rad[i]
			_remove_enemy(i)
			_emit({"type": "sac_hatch", "pos": pos, "radius": from_r, "etype": enemy_idx[d.id], "color": d.color})
			_burst_out(str(d.hatch_into), pos, int(d.hatch_count), 300.0, from_r, float(d.hatch_speed), CB_FRAG)
			continue
		if e_phase[i] == 4 and _tbeh[e_type[i]] == BEH_HOARDER:  # it got away with your gems
			hoarders_lost += 1
			_emit({"type": "hoarder_gone", "pos": pos, "xp": e_adir[i].x, "radius": e_rad[i]})
			_remove_enemy(i)
			continue
		if rift_power != "" and rift_state != RIFT_ACTIVE:
			rp_kills = minf(rp_kills + 1.0, rift_power_cost())
		kills += 1
		if not _landing_clear:
			_add_streak()
		if ability != "":
			if ab_t > 0.0:
				if ability == "stasis":
					stasis_kills += 1
			else:
				ab_kills = minf(ab_kills + 1.0, ability_cost())
		if lysis > 0.0:
			lysed.append([pos, e_maxhp[i] * lysis / _vhp()])  # not scaled by Virulence (like the dash)
		if feed > 0.0:  # Lab: Feed
			p_hp = minf(p_max_hp, p_hp + feed)
		if refuel > 0.0 and p_dash_t > 0.0:  # Lab: Refuel
			p_dash_cd = maxf(0.0, p_dash_cd - refuel)
		kills_by_type[d.id] = int(kills_by_type.get(d.id, 0)) + 1
		if e_plague[i] > 0.0:
			spreads.append(pos)
		_fill_outbreak(elite, d.behavior == "boss")
		if outbreak_t > 0.0:
			frenzy_kills += 1
		if e_gild[i] == 1:
			gilded_kills += 1
		if _volatile.has(e_uid[i]):
			bursts.append([pos, e_maxhp[i], int(_volatile[e_uid[i]])])
			_volatile.erase(e_uid[i])
		if def_on:
			if elite:
				biomass += float(dcfg.biomass_elite)
			elif d.behavior == "boss":
				biomass += float(dcfg.biomass_boss)
			else:
				biomass += float(d.cost) * float(dcfg.biomass_per_cost)
		_emit({"type": "kill", "pos": pos, "color": d.color, "radius": e_rad[i], "elite": elite, "gilded": e_gild[i] == 1, "uid": e_uid[i], "src": _src, "etype": e_type[i], "quiet": _landing_clear or held})
		if items != null and not items.statues.is_empty():
			items.on_kill(self, e_uid[i])
		if elite:
			elites_killed += 1
			_drop_gem(pos, float(data.waves.elites.xp))
			var loot := int(bal.chests.elite_items) if not _landing_clear else 0  # her landing: XP, not loot
			var tr := float(stats.get("treasure", 0.0))  # Lab: Treasure Sense
			if tr > 0.0 and rng.randf() < tr:
				loot += int(lab_cfg.get("treasure_items", 1))
			if items != null and items.hunters.has(e_uid[i]):  # Lucky Coin, tails: the chest it carried
				loot = maxi(loot, int(items.defs.coin.chest_items))
				items.hunters.erase(e_uid[i])
			if loot > 0:
				_drop_chest(pos, loot)
			if float(stats.get("dash_reset", 0.0)) > 0.0:
				p_dash_charges = dash_max_charges()
				p_dash_cd = 0.0
			_emit({"type": "elite_killed", "pos": pos})
			var be: Dictionary = elite_cfg.get("affixes", {}).get("burst", {})
			if not be.is_empty() and not _landing_clear and (affix_id(i) == "burst" or affix2_id(i) == "burst"):  # Burster
				_emit({"type": "germ_burst", "pos": pos, "radius": e_rad[i], "color": enemy_defs[enemy_idx[str(be.spawn)]].color, "big": true})
				_burst_out(str(be.spawn), pos, int(be.count), float(be.push), e_rad[i])
		elif d.behavior == "boss":
			boss_killed = true
			if terr != null and bool(bal.territory.get("objective", {}).get("boss_kill_wins", false)) and _cure_t < 0.0:
				_cure_t = float(bal.territory.objective.get("cure_delay_s", 1.5))
			elif bool(bal.get("boss_kill_wins", false)) and _cure_t < 0.0 and not def_on:  # campaign: the stage boss's death clears the stage
				_cure_t = float(bal.get("boss_kill_delay_s", 1.5))
				if not bal.get("victory_purge", {}).is_empty():  # round 5: her death wave pops the dish
					_purge_r = 0.0
					_purge_wait = float(bal.victory_purge.get("delay_s", 0.0))  # as her body breaks apart
					_purge_at = pos
			_drop_gem(pos, float(d.xp))
			if not (bool(bal.get("boss_kill_wins", false)) and not def_on):  # campaign: the stage is won, her chest would only hijack the win beat (critic round 9)
				_drop_chest(pos, int(bal.chests.boss_items))
			if boss_kill_t < 0.0:
				boss_kill_t = time
			# Her moves die with her (B-029): the slam's warning ring stayed on the floor, and
			# Nucleus's next boss started where this one stopped.
			boss_phase = 1
			boss_slam = 0
			boss_sig = 0
			daughter_spawned = false
			if not dm.is_empty():
				bosses_down += 1
				boss_killed = false  # the match goes on
				if items != null:
					items.boss_down(self)
			_emit({"type": "boss_killed", "pos": pos})
		else:
			if e_cb[i] & CB_FRAG == 0:  # fragments drop nothing
				if not held:
					_drop_gem(pos, float(d.xp))
				_roll_pickup(pos)
				if _tbeh[e_type[i]] >= BEH_MIMIC and not _landing_clear:
					_rob(i, d, pos)
			if _try_convert(i, d):
				continue
		var frag: bool = not held and not _cb_frag.is_empty() and not _landing_clear and not elite and d.behavior != "boss" and e_cb[i] & CB_FRAG == 0 and not d.has("split_into") and e_rad[i] <= float(_cb_frag.max_radius)
		if e_cb[i] & (CB_CLOT | CB_PUFF) and not _landing_clear and not boss_killed and not held:
			_trait_death(e_cb[i], pos)
		var burst_r := e_rad[i]
		if _tbeh[e_type[i]] == BEH_SAC:
			sacs_popped += 1
		_remove_enemy(i)
		if held:
			pass
		elif d.has("split_push"):  # Colony and its clumps, an Egg Sac: they fly out of it
			if not _landing_clear:
				_emit({"type": "germ_burst", "pos": pos, "radius": burst_r, "color": enemy_defs[enemy_idx[d.split_into]].color, "big": d.id == "colony"})
				_burst_out(str(d.split_into), pos, int(d.split_count), float(d.split_push), burst_r)
		elif d.has("split_into"):
			for k in int(d.split_count):
				_add_enemy(d.split_into, pos + Vector2(rng.randf_range(-14, 14), rng.randf_range(-14, 14)))
		if frag and rng.randf() < float(_cb_frag.chance) and hostile_count() < int(data.waves.max_alive) + int(_cb_frag.get("over_cap", 0)):
			_fragments(pos)
	# Indices moved: keep the spatial grid valid for the rest of this step.
	_rebuild_grid()
	if not spreads.is_empty():
		var o: Dictionary = bal.outbreak
		for p in spreads:
			for k: int in query(p, float(o.spread_radius)):
				e_plague[k] = maxf(e_plague[k], float(o.infect_s))
	if not bursts.is_empty():
		_volatile_bursts(bursts)
	if not lysed.is_empty():
		_lysis_bursts(lysed)


func _hurt(amount: float, cause: String, from: Vector2 = Vector2.INF) -> void:
	if cheat_god or bal.get("debug", {}).get("invincible", false):
		return
	if _cure_t >= 0.0:
		return  # the boss is dead: nothing takes the win back
	var ev := float(stats.get("evasion", 0.0))  # Lab: Evasion (only while moving)
	if ev > 0.0 and p_move.length_squared() > 0.04 and rng.randf() < ev:
		dodges += 1
		p_iframes = 0.25
		_emit({"type": "dodge", "pos": p_pos})
		return
	if float(stats.get("shield", 0.0)) > 0.0 and shield_cd <= 0.0:
		shield_cd = float(stats.shield)  # Lab: Biofilm eats the hit
		p_iframes = float(lab_cfg.get("shield_iframes_s", 0.6))
		_emit({"type": "shield_block", "pos": p_pos, "from": from})
		if float(stats.get("shield_nova", 0.0)) > 0.0:
			_shield_nova()
		return
	if outbreak_t > 0.0:
		amount *= float(bal.outbreak.get("damage_taken_mult", 1.0))  # frenzy: half damage
	amount *= float(bal.get("difficulty", {}).get("damage_taken_mult", 1.0))
	if p_hp < p_max_hp * float(lab_cfg.get("last_stand_hp", 0.3)):
		amount *= 1.0 - clampf(float(stats.get("last_stand", 0.0)), 0.0, 0.8)  # Lab: Last Stand
	var taken := amount * _dmg_mult() * (1.0 - clampf(float(stats.armor), 0.0, 0.8)) * (1.0 + float(stats.get("dmg_taken", 0.0)))
	var saved := false
	var sn: Dictionary = bal.get("safety_net", {})
	if not sn.is_empty():
		max_hit_frac = maxf(max_hit_frac, taken / maxf(p_max_hp, 1.0))
		var healthy := p_hp >= p_max_hp * float(sn.guard_above)
		var floor_hp := p_max_hp * float(sn.leave_frac)
		if healthy:
			_healthy_hit_t = time
		if healthy and p_hp - taken < floor_hp:
			big_hits += 1
		if bool(sn.get("enabled", false)) and int(bal.get("virulence", 1)) <= int(sn.get("max_virulence", 1)):
			if healthy and p_hp - taken < floor_hp:
				taken = maxf(p_hp - floor_hp, 0.0)  # one hit from a healthy bar never takes you below the floor
				saved = true
				net_saves += 1
			elif p_hp <= p_max_hp * float(sn.low_hp_frac):
				taken *= float(sn.low_hp_mult)  # the last sliver is tougher than it looks
	p_hp -= taken
	if terr != null and not terr.trail_cells.is_empty():
		_trail_hit = true  # no Perfect Loop for this trail
	if bool(skill.get("streak_power_breaks_on_hit", false)) and taken > 0.0:
		_power_from = streak  # streak power starts over (the streak itself goes on)
		if streak_buff >= 0:
			streak_buff = -1
			_emit({"type": "streak_power_lost"})
	if float(bal.get("hp_floor", 0.0)) > 0.0:  # prologue: you can't die (never told)
		p_hp = maxf(p_hp, p_max_hp * float(bal.hp_floor))
	if float(stats.get("clot", 0.0)) > 0.0 and p_hp > 0.0:  # Lab: Clotting heals part of it back
		clot_pool += taken * float(stats.clot)
		clot_rate = clot_pool / maxf(float(lab_cfg.get("clot_s", 4.0)), 0.1)
	if float(stats.get("recoil", 0.0)) > 0.0 and p_hp > 0.0:
		_recoil()
	if float(stats.get("inflame", 0.0)) > 0.0 and taken > 0.0:
		_inflame()
	p_iframes = float(bal.player.iframes_s) * (1.0 + float(stats.get("iframes_pct", 0.0)))  # Lab: Thick Skin
	if saved:
		p_iframes = maxf(p_iframes, float(sn.get("iframes_s", 1.0)))
		_emit({"type": "safety_net", "pos": p_pos})
	_emit({"type": "hurt", "amount": amount, "from": from, "cause": cause})  # from: where the hit came from (HUD direction glow)
	if p_hp <= 0.0 and rift_state == RIFT_ACTIVE:
		p_hp = 1.0  # a rift can't kill you: thrown out at 1 HP with a frozen head start
		_rift_exit("eject")
		return
	if p_hp <= 0.0 and float(stats.get("second_wind", 0.0)) > 0.0 and not second_wind_used:
		_second_wind()
		return
	if p_hp <= 0.0:
		p_hp = 0.0
		if time - _healthy_hit_t <= float(sn.get("burst_window_s", 1.5)):
			burst_deaths += 1  # healthy to dead in a moment
		if def_on:
			# Nucleus mode: you reform at the nucleus; only losing it ends the run.
			p_down = float(dcfg.respawn_s)
			p_dash_t = 0.0
			_emit({"type": "player_down", "cause": cause})
			return
		state = "dead"
		death_cause = cause
		_emit({"type": "death"})


func _contact_damage() -> void:
	if p_iframes > 0.0 or state != "playing" or p_down > 0.0:
		return
	for i: int in query(p_pos, p_radius):
		if e_hp[i] > 0.0 and e_stun[i] <= 0.0:
			var d: Dictionary = enemy_defs[e_type[i]]
			if float(d.damage) <= 0.0 or (e_phase[i] == 3 and _tbeh[e_type[i]] == BEH_LEECH):
				continue  # an Egg Sac is harmless to touch; a clinging Leech drinks instead
			if e_uid[i] == rift_uid:
				_hurt(float(bal.rift.boss.contact_damage), "rift_boss", e_pos[i])
				return
			if e_elite[i] == 1:
				var dmg := float(d.damage) * float(data.waves.elites.damage_mult)
				if rush_phase(i) == RUSH_GO:
					dmg *= float(_rush[e_uid[i]].cfg.dmg_mult)
					_rush[e_uid[i]].hit = true
				_hurt(dmg, "elite_" + d.id, e_pos[i])
			else:
				_hurt(float(d.damage), d.id, e_pos[i])
			return


func _drop_gem(pos: Vector2, value: float) -> void:
	if _landing_clear:  # her landing's kills give part XP (no level-up cascade during her intro)
		value *= float(_entrance.get("xp_mult", 1.0))
	if g_pos.size() >= int(bal.xp.max_gems):
		# At the cap: fold the gem farthest from the player into its nearest
		# neighbour, then drop this one normally where the germ died. (It used
		# to merge into a random gem, often far off-screen, so nearby kills
		# looked like they dropped nothing.) No XP is lost.
		rng.randi()  # keep the random sequence identical to the old random pick
		var far := 0
		var far_d := -1.0
		for k in g_pos.size():
			var d2 := g_pos[k].distance_squared_to(p_pos)
			if d2 > far_d:
				far_d = d2
				far = k
		var near := -1
		var near_d := INF
		for k in g_pos.size():
			if k == far:
				continue
			var d2 := g_pos[k].distance_squared_to(g_pos[far])
			if d2 < near_d:
				near_d = d2
				near = k
		if near >= 0:
			g_val[near] += g_val[far]
		g_pos[far] = pos
		g_val[far] = value
		g_pull[far] = 0
		g_born[far] = time
		return
	g_pos.append(pos)
	g_val.append(value)
	g_pull.append(0)
	g_born.append(time)


func _update_gems(dt: float) -> void:
	var pr := float(bal.player.pickup_radius) * (1.0 + float(stats.magnet))
	var speed := float(bal.xp.gem_speed)
	var gain := (1.0 + float(stats.xp_gain)) * float(bal.xp.get("gain_mult", 1.0)) * tut_xp_mult
	if outbreak_t > 0.0:
		gain *= float(bal.outbreak.get("xp_mult", 1.0))  # frenzy: boosted XP
	var drift := float(bal.xp.get("drift_after_s", 0.0))  # campaign: a gem left lying this long flies to you (no vacuum chore, less clutter)
	var i := 0
	while i < g_pos.size():
		var off := p_pos - g_pos[i]
		var d := off.length()
		if g_pull[i] == 0 and (d < pr or (drift > 0.0 and time - g_born[i] > drift)):
			g_pull[i] = 1
		if g_pull[i] == 1:
			if d < p_radius + 8.0:
				xp += g_val[i] * gain
				_emit({"type": "pickup", "value": g_val[i]})
				_take_gem(i)
				continue
			g_pos[i] = g_pos[i] + off / d * minf(d, speed * dt)
		elif flow != Vector2.ZERO:
			g_pos[i] += flow * _flow_gem * dt  # loose gems float off with the current
		i += 1
	var levelled := false
	while xp >= xp_next:
		xp -= xp_next
		level += 1
		xp_next = Progression.xp_needed(bal, level)
		pending_levelups += 1
		levelled = true
		_emit({"type": "level_gained", "level": level, "banked": pending_levelups})
	if levelled:
		_levelup_wave()


## Level-up shockwave (balance.xp.levelup_wave): nearby germs get shoved back
## (more the closer they are), no damage; elites and the boss resist as usual.
func _levelup_wave() -> void:
	var lw: Dictionary = bal.xp.get("levelup_wave", {})
	var r := float(lw.get("radius", 0.0))
	if r <= 0.0:
		return
	var push := float(lw.knock)
	for i: int in query(p_pos, r):
		var off := e_pos[i] - p_pos
		var d := off.length()
		var dir := off / d if d > 0.001 else Vector2.RIGHT
		var resist := float(enemy_defs[e_type[i]].get("knock_resist", 0.0))
		if e_elite[i] == 1:
			resist = maxf(resist, float(data.waves.elites.knock_resist))
		e_knock[i] += dir * push * (1.0 - 0.5 * clampf(d / r, 0.0, 1.0)) * (1.0 - resist)
	_emit({"type": "levelup_wave", "pos": p_pos, "radius": r})


func _roll() -> Array:
	var u: Dictionary = bal.upgrades
	var n := int(u.offers_per_level) + int(stats.get("extra_offers", 0.0))  # Lab: Lucky Strain
	var out := Upgrades.roll_offers(_offerable(), owned, _offer_rng, n, int(u.max_weapons), float(u.owned_weight_mult), offer_bias())
	# Campaign: every early pick has a weapon on it (a first level-up of only
	# passives and dash cards read as "nothing happened").
	if level <= int(u.get("weapon_offer_until", 0)) and not out.is_empty() and not out.any(func(id: String) -> bool: return upgrade_defs[id].type == "weapon"):
		var held := 0
		for id in owned:
			if upgrade_defs.has(id) and upgrade_defs[id].type == "weapon":
				held += 1
		var weapons: Array = _offerable().filter(func(d: Dictionary) -> bool:
			return d.type == "weapon" and int(owned.get(d.id, 0)) < Upgrades.max_level(d) and (owned.has(d.id) or held < int(u.max_weapons)))
		if not weapons.is_empty():
			out[_offer_rng.randi() % out.size()] = str(weapons[_offer_rng.randi() % weapons.size()].id)
	return out


## Shop evolution upgrades (evo_<weapon>) raise the odds of that weapon being
## offered, in proportion to the share of its tiers you own: x(1 +
## evo_offer_bias * share) for the weapon and x(1 + evo_partner_bias * share)
## for its evolution partner. Equal tiers = equal odds among the four; no
## tiers = no change.
func offer_bias() -> Dictionary:
	var out := {}
	var u: Dictionary = bal.upgrades
	for weapon in evolution_defs:
		var cap := float(_evo_cap.get(weapon, 0.0))
		var share := clampf(float(stats.get("evo_" + weapon, 0.0)) / cap, 0.0, 1.0) if cap > 0.0 else 0.0
		if share <= 0.0:
			continue
		out[weapon] = float(out.get(weapon, 1.0)) * (1.0 + float(u.get("evo_offer_bias", 0.0)) * share)
		var partner := str(evolution_defs[weapon].requires)
		if partner != "":
			out[partner] = float(out.get(partner, 1.0)) * (1.0 + float(u.get("evo_partner_bias", 0.0)) * share)
	# A small deck (ARSENAL, balance.deck_bonus weapon_offers; hidden): its
	# weapons show up more often, so the passives can't crowd them out.
	var deck: Array = bal.get("deck", [])
	var m := float(Arsenal.bonus_tier(bal, deck.size()).get("weapon_offers", 1.0)) if not deck.is_empty() else 1.0
	if m != 1.0:
		for id in deck:
			out[id] = float(out.get(id, 1.0)) * m
	return out


## Upgrades that make sense right now: a card with "requires_stat" (Volatile
## needs dash damage) is only offered once that stat is above zero.
func _offerable() -> Array:
	var out := []
	for d in upgrade_list:
		var need := str(d.get("requires_stat", ""))
		if need == "" or float(stats.get(need, 0.0)) > 0.0:
			out.append(d)
	return out


func _open_levelup() -> void:
	if not dm.is_empty():  # the nth level-up offers the same cards to everyone who picked the same way
		_offer_rng.seed = int(dm.seed) + 7919 * (_lu_count + 1)
	offers = _roll()
	if not forced_offers.is_empty():
		offers = _forced(forced_offers.pop_front(), offers)
	_lu_count += 1
	_pick_mutation()
	if mutation_all:
		_emit({"type": "mutation"})
	_roll_side_effect()
	if offers.is_empty():
		pending_levelups = 0
		p_hp = minf(p_max_hp, p_hp + p_max_hp * float(bal.upgrades.heal_when_all_maxed))
		return
	state = "levelup"
	_emit({"type": "level_up", "level": level})


# ===================================================== upgrades and chests

## Raises an upgrade one level (level-up pick or chest), healing on max HP gain.
func _apply_level(id: String) -> void:
	owned[id] = int(owned.get(id, 0)) + 1
	var old_max := p_max_hp
	_recompute_stats()
	if p_max_hp > old_max:
		p_hp += p_max_hp - old_max
	for wid in ready_evolutions():
		if not _evo_announced.has(wid):
			_evo_announced[wid] = true
			_emit({"type": "evolution_ready", "weapon": wid, "name": evolution_defs[wid].name})


func _drop_chest(pos: Vector2, n: int) -> void:
	c_pos.append(pos)
	c_items.append(n)


func _open_chest(n: int) -> void:
	chests_opened += 1
	chest_rewards = []
	if showcase != "" and not evolved.has(showcase) and evolution_defs.has(showcase):
		_showcase_chest()  # prologue: this chest evolves the showcase weapon
		n = 1
	for k in n:
		chest_rewards.append(_chest_reward())
	if items != null:
		var got := items.find_in_chest()
		if got != "":
			var gd: Dictionary = items.defs[got]
			chest_rewards.append({"kind": "item", "id": got, "name": gd.name, "desc": gd.text, "level": 0})
			_emit({"type": "item_found", "id": got})
	state = "chest"
	_emit({"type": "chest", "rewards": chest_rewards})


## One chest item: an evolution if one is ready, else a level of something
## you already own, else a new item, else a heal.
func _chest_reward() -> Dictionary:
	var ready := ready_evolutions()
	if not ready.is_empty():
		var wid: String = ready[0]
		var ev: Dictionary = evolution_defs[wid]
		evolved[wid] = ev.id
		_recompute_stats()
		_emit({"type": "evolution", "id": ev.id, "weapon": wid})
		return {"kind": "evolution", "id": ev.id, "name": ev.name, "desc": ev.desc, "level": 0}
	var pool := []
	for u in _offerable():
		var lv := int(owned.get(u.id, 0))
		if lv > 0 and lv < Upgrades.max_level(u):
			pool.append(u.id)
	if pool.is_empty():
		pool = _roll()
	if pool.is_empty():
		p_hp = minf(p_max_hp, p_hp + p_max_hp * float(bal.chests.heal_when_nothing))
		return {"kind": "heal", "id": "", "name": "Nutrients", "desc": "Restores health", "level": 0}
	var id: String = pool[rng.randi() % pool.size()]
	_apply_level(id)
	var def: Dictionary = upgrade_defs[id]
	return {"kind": "upgrade", "id": id, "name": def.name, "desc": Upgrades.describe(def, owned[id], Upgrades.extra_nouns(upgrade_defs, owned)), "level": owned[id]}


func _roll_pickup(pos: Vector2) -> void:
	var pk: Dictionary = bal.pickups
	if i_pos.size() >= int(pk.max_on_map):
		return
	var r := rng.randf()
	var acc := 0.0
	for k in PICKUP_KINDS.size():
		acc += float(pk.chances.get(PICKUP_KINDS[k], 0.0))
		if r < acc:
			i_pos.append(pos)
			i_kind.append(k)
			return


func _update_pickups() -> void:
	if state != "playing":
		return
	var cr := p_radius + float(bal.chests.pickup_radius)
	var won_beat := boss_killed and not def_on and bool(bal.get("boss_kill_wins", false))  # a leftover chest must not cut into STAGE CLEARED
	for i in range(c_pos.size() - 1 if not won_beat else -1, -1, -1):
		if c_pos[i].distance_squared_to(p_pos) < cr * cr:
			var n := c_items[i]
			c_pos.remove_at(i)
			c_items.remove_at(i)
			_open_chest(n)
			return
	var ir := p_radius + float(bal.pickups.pickup_radius)
	for i in range(i_pos.size() - 1, -1, -1):
		if i_pos[i].distance_squared_to(p_pos) < ir * ir:
			var kind: String = PICKUP_KINDS[i_kind[i]]
			var pos := i_pos[i]
			i_pos.remove_at(i)
			i_kind.remove_at(i)
			_apply_pickup(kind, pos)


## `vacuum_radius` / `bomb_radius` > 0 override the pickup's reach
## (Outbreak's versions are local: a full-screen bomb was too strong).
func _apply_pickup(kind: String, pos: Vector2, announce: bool = true, vacuum_radius: float = 0.0, bomb_radius: float = 0.0) -> void:
	var pk: Dictionary = bal.pickups
	match kind:
		"vacuum":
			if vacuum_radius <= 0.0:
				g_pull.fill(1)
			else:
				var r2 := vacuum_radius * vacuum_radius
				for i in g_pos.size():
					if g_pos[i].distance_squared_to(p_pos) < r2:
						g_pull[i] = 1
		"heal":
			p_hp = minf(p_max_hp, p_hp + p_max_hp * float(pk.heal_frac))
		"bomb":
			var r := bomb_radius if bomb_radius > 0.0 else float(pk.bomb_radius)
			for i: int in query(p_pos, r):
				var tough := e_elite[i] == 1 or _tbeh[e_type[i]] == BEH_BOSS
				var push := (e_pos[i] - p_pos).normalized() * 300.0
				_damage(i, float(pk.bomb_damage) if tough else 1.0e6, push, tough)
			_process_dead()
	if announce:
		_emit({"type": "pickup_item", "kind": kind, "pos": pos})


# ================================================================ territory

## Holding more of the dish makes the infection fight back harder.
func _pressure(per_infected: float) -> float:
	if terr == null:
		return 1.0
	return 1.0 + per_infected * terr.infected_fraction()


## territory.budget_base, faded out by Virulence: whole at V1, none from
## V`budget_base_until_v` (0 = no fade), so the bigger crowd livens the early
## levels without stacking on the high ones' ramp.
func dish_budget_base() -> float:
	var base := float(bal.territory.get("budget_base", 1.0))
	var until := int(bal.territory.get("budget_base_until_v", 0))
	if until <= 1:
		return base
	var v := int(bal.get("virulence", 1))
	return 1.0 + (base - 1.0) * clampf(float(until - v) / float(until - 1), 0.0, 1.0)


func _update_territory(dt: float) -> void:
	# budget_base (experimental overhaul, 2026-12-20): a bigger crowd all run long
	# in the dish (it spreads out over a far bigger area than a screen). 1 = before.
	director.budget_mult = dish_budget_base() * _pressure(float(bal.territory.get("pressure_budget_per_infected", 0.0)))
	var lost_before := terr.trails_lost
	if terr.trail_cells.is_empty():
		_trail_hit = false  # a new trail starts clean
	var had_trail := not terr.trail_cells.is_empty()
	var left := terr.trail_time_left()
	var hit := _trail_hit
	var claimed := terr.update_player(p_pos, dt)
	if terr.trails_lost > lost_before:
		_emit({"type": "trail_lost"})
	if not claimed.is_empty():
		var pl: Dictionary = skill.get("perfect_loop", {})
		var perfect := had_trail and not hit and claimed.size() >= int(pl.get("min_tiles", 1)) and not pl.is_empty()
		var clutch := had_trail and left <= float(skill.get("clutch_claim", {}).get("last_s", -1.0))
		_on_claim(claimed, perfect, clutch)
	elif had_trail and not terr.trail_cells.is_empty() and left > float(skill.get("clutch_claim", {}).get("last_s", -1.0)) and terr.trail_time_left() <= float(skill.get("clutch_claim", {}).get("last_s", -1.0)):
		_emit({"type": "trail_red"})  # the trail starts flashing: a Clutch Claim is possible now
	_terr_tick += dt
	var tick := float(bal.territory.tick_s)
	if _terr_tick < tick:
		return
	_terr_tick -= tick
	# Enemies on our land take damage and eat it back.
	var t: Dictionary = bal.territory
	var dmg := float(t.enemy_dps) * tick
	var erode := float(t.erosion_per_s) * tick
	var lost := 0
	for i in e_pos.size():
		if e_team[i] == 1:
			continue
		var ti := terr.index_of(e_pos[i])
		if ti < 0 or terr.tiles[ti] != Territory.OWNED:
			continue
		_damage(i, dmg, Vector2.ZERO, false)
		var mult := 1.0
		if e_elite[i] == 1:
			mult = float(t.elite_erosion_mult)
		elif _tbeh[e_type[i]] == BEH_BOSS:
			mult = float(t.boss_erosion_mult)
		if terr.erode(ti, erode * mult):
			lost += 1
	if lost > 0:
		_emit({"type": "land_lost", "tiles": lost})
	_process_dead()


## Newly enclosed land bursts: enemies standing on it lose a chunk of max HP.
## Perfect Loop (no damage taken since the trail began): double claim XP.
## Clutch Claim (closed while the trail was flashing,
## in its last seconds): every germ inside that survives is stunned.
func _on_claim(claimed: PackedInt32Array, perfect: bool = false, clutch: bool = false) -> void:
	claims += 1
	var set := {}
	for i in claimed:
		set[i] = true
	var pl: Dictionary = skill.get("perfect_loop", {})
	var frac := float(bal.territory.claim_burst_frac)
	var inside := []
	for i in e_pos.size():
		if e_team[i] == 0 and set.has(terr.index_of(e_pos[i])) and _tbeh[e_type[i]] != BEH_BOSS:
			inside.append(e_uid[i])
			_damage(i, e_maxhp[i] * (minf(frac, float(bal.territory.get("claim_burst_elite_frac", frac))) if e_elite[i] == 1 else frac), Vector2.ZERO)
	_process_dead()
	var stunned := 0
	if clutch:
		var stun := float(skill.clutch_claim.get("stun_s", 2.0))
		for i in e_pos.size():
			if inside.has(e_uid[i]):
				e_stun[i] = maxf(e_stun[i], stun)
				stunned += 1
		clutch_claims += 1
		_emit({"type": "clutch_claim", "stunned": stunned})
	# Bigger loops pay out: XP per claimed tile.
	var xp_mult := float(pl.get("xp_mult", 1.0)) if perfect else 1.0
	xp += claimed.size() * float(bal.territory.get("claim_xp_per_tile", 0.0)) * (1.0 + float(stats.xp_gain)) * float(bal.xp.get("gain_mult", 1.0)) * xp_mult
	if perfect:
		perfect_loops += 1
		_emit({"type": "perfect_loop", "tiles": claimed.size()})
	_emit({"type": "claim", "tiles": claimed.size(), "cells": claimed, "infected": terr.infected_fraction()})
	_check_objective()


## Disinfection objective (territory.objective, absent = off): clean-land
## milestones pay rewards ({at, heal, surge, chest, boss}); the one with
## `boss` calls the Mother Cell now instead of at its scripted time, and with
## boss_kill_wins its death ends the run as a win (after cure_delay_s).
func _check_objective() -> void:
	var obj: Dictionary = bal.territory.get("objective", {})
	var ms: Array = obj.get("milestones", [])
	var f := terr.infected_fraction()
	while clean_goal < ms.size() and f >= float(ms[clean_goal].at):
		var m: Dictionary = ms[clean_goal]
		clean_goal += 1
		var hf := float(m.get("heal", 0.0))
		if hf > 0.0 and p_hp > 0.0:
			p_hp = minf(p_max_hp, p_hp + p_max_hp * hf)
		if bool(m.get("surge", false)) and bool(bal.get("outbreak", {}).get("enabled", false)) and outbreak_t <= 0.0 and outbreak < 1.0:
			outbreak = 1.0
			_emit({"type": "outbreak_ready"})
		var called := false
		if bool(m.get("boss", false)) and not boss_called and director.skip_event("boss"):
			boss_called = true
			called = true
			_add_enemy("boss", _spawn_point())
			_emit({"type": "boss_spawn", "pos": e_pos[e_pos.size() - 1]})
		_emit({"type": "clean_milestone", "index": clean_goal - 1, "at": float(m.at), "boss": called, "chest": int(m.get("chest", 0))})
		if int(m.get("chest", 0)) > 0:
			_drop_chest((p_pos + Vector2(0, -90)).limit_length(terr.radius - 80.0), int(m.chest))


# =============================================================== conversion

func _ally_cap() -> int:
	return int(bal.conversion.max_allies) + int(stats.get("ally_cap", 0.0))


## A killed (non-elite, non-boss) enemy may rise again on our side. If the
## swarm is full, the conversion "feeds" it instead: a lasting power boost to
## every ally plus a heal, so late conversions still count.
func _try_convert(i: int, d: Dictionary) -> bool:
	if not conv_on or d.behavior == "boss":
		return false
	var chance := float(bal.conversion.base_chance) + float(stats.get("convert", 0.0))
	if rng.randf() >= chance:
		return false
	var c: Dictionary = bal.conversion
	p_hp = minf(p_max_hp, p_hp + float(stats.get("convert_heal", 0.0)))
	if ally_count >= _ally_cap():
		swarm_power = minf(swarm_power + float(c.feed_power), float(c.feed_power_max))
		for k in e_pos.size():
			if e_team[k] == 1:
				e_hp[k] = minf(e_maxhp[k], e_hp[k] + e_maxhp[k] * float(c.feed_heal_frac))
				e_flash[k] = 0.1
		_emit({"type": "swarm_feed", "pos": e_pos[i], "power": swarm_power})
		return false
	e_team[i] = 1
	e_hp[i] = e_maxhp[i] * float(c.ally_hp_mult) * (1.0 + float(stats.get("ally_power", 0.0)) + swarm_power)
	e_maxhp[i] = e_hp[i]
	e_spd[i] = maxf(float(d.speed) * float(c.ally_speed_mult), float(bal.player.speed) * 1.5)
	e_life[i] = float(c.ally_lifetime_s) * (1.0 + float(stats.get("ally_cap", 0.0)) / 20.0)
	e_knock[i] = Vector2.ZERO
	e_timer[i] = 0.5
	e_flash[i] = 0.2
	e_phase[i] = 0  # drop any enemy wind-up (Lancer dash)
	e_dir[i] = Vector2.INF  # Hunt/Harvest goal: none yet
	ally_count += 1
	conversions += 1
	_emit({"type": "convert", "pos": e_pos[i]})
	return true


## Allies follow the current order (set_ally_order). Every ally keeps a slot
## on a slowly turning ring around the player; Guard holds it (body-blocking
## and brawling with whatever reaches them), Hunt widens it and sends each
## ally at the nearest germ near the player, Harvest sends them to stray XP
## gems. Ranged allies fire outward in every order, and all allies soak
## enemy shots that hit them.
func _ally_velocity(i: int, t: int, beh: int, pos: Vector2, to_p: Vector2, dist: float, dt: float) -> Vector2:
	var c: Dictionary = bal.conversion
	e_life[i] -= dt
	if e_life[i] <= 0.0 and e_hp[i] > 0.0:
		e_hp[i] = 0.0
		_dead[i] = true
	var ring := minf(float(c.ring_radius) + float(c.ring_radius_per_ally) * _ally_slots, float(c.ring_radius_max))
	ring *= float(_order.get("ring_mult", 1.0))
	var ang := TAU * _ally_slot / _ally_slots + time * float(c.ring_spin)
	_ally_slot += 1
	var slot := p_pos + Vector2(cos(ang), sin(ang)) * ring
	var leash := float(c.teleport_distance)
	if ally_order == ORDER_HARVEST:
		leash = maxf(leash, float(_order.radius) + 200.0)
	if dist > leash:
		_ally_snap = slot
		return Vector2.ZERO
	_ally_block_shots(i, pos)
	var frenzy := outbreak_t > 0.0
	if beh == BEH_RANGED:
		e_timer[i] -= dt
		if e_timer[i] <= 0.0:
			var tgt := _nearest_enemy(pos, float(c.ally_shot_range))
			if tgt >= 0:
				var d: Dictionary = enemy_defs[t]
				e_timer[i] = float(d.fire_cooldown) * 0.6 / (float(bal.outbreak.get("ally_speed_mult", 1.0)) if frenzy else 1.0)
				_ally_shot(pos, (e_pos[tgt] - pos).normalized(), float(d.shot_damage) * _ally_power())
	var goal := slot
	if ally_order == ORDER_HUNT:
		if (i + _frame) % 3 == 0:  # retarget every 3rd frame per ally
			var tg := _hunt_target(pos)
			e_dir[i] = e_pos[tg] if tg >= 0 else Vector2.INF
		if e_dir[i] != Vector2.INF:
			goal = e_dir[i]
			if beh == BEH_RANGED:  # shooters hold off at half their range
				var away := pos - goal
				goal += (away / maxf(away.length(), 0.001)) * float(c.ally_shot_range) * 0.5
	elif ally_order == ORDER_HARVEST:
		if (i + _frame) % 3 == 0 or e_dir[i] == Vector2.INF:
			e_dir[i] = _harvest_target(pos)
		if e_dir[i] != Vector2.INF:
			goal = e_dir[i]
			_gem_claims.append(goal)
			if pos.distance_squared_to(goal) < (e_rad[i] + float(_order.grab)) ** 2:
				_grab_gems(pos, e_rad[i] + float(_order.grab))
				e_dir[i] = Vector2.INF
	var spd := e_spd[i] * float(_order.get("speed_mult", 1.0))
	if frenzy:
		spd *= float(bal.outbreak.get("ally_speed_mult", 1.0))
	var to_goal := goal - pos
	var len := to_goal.length()
	if len < 1.0:
		return Vector2.ZERO
	return to_goal / len * minf(spd, len / maxf(dt, 0.001))


## Hunt: the nearest germ to this ally among those within the order's radius
## of the player (elites count as 2x closer), or -1.
func _hunt_target(from: Vector2) -> int:
	var r2 := float(_order.radius) ** 2
	var best := -1
	var best_d := INF
	for j in e_pos.size():
		if e_team[j] != 0 or e_hp[j] <= 0.0 or e_pos[j].distance_squared_to(p_pos) > r2:
			continue
		var d2 := e_pos[j].distance_squared_to(from)
		if e_elite[j] == 1 or _tbeh[e_type[j]] == BEH_BOSS:
			d2 *= 0.25
		if d2 < best_d:
			best_d = d2
			best = j
	return best


## Harvest: the nearest gem to this ally that isn't already flying to the
## player, lies outside the player's pickup range but inside the order's
## radius, and that no other ally is fetching this frame. INF if none.
func _harvest_target(from: Vector2) -> Vector2:
	var pr := float(bal.player.pickup_radius) * (1.0 + float(stats.magnet))
	var pr2 := pr * pr
	var r2 := float(_order.radius) ** 2
	var best := Vector2.INF
	var best_d := INF
	for k in g_pos.size():
		if g_pull[k] == 1:
			continue
		var gp := g_pos[k]
		var dp := gp.distance_squared_to(p_pos)
		if dp < pr2 or dp > r2:
			continue
		var d2 := gp.distance_squared_to(from)
		if d2 >= best_d:
			continue
		var taken := false
		for q in _gem_claims:
			if q.distance_squared_to(gp) < 900.0:
				taken = true
				break
		if not taken:
			best_d = d2
			best = gp
	return best


## Harvest: gems an ally touches fly to the player (full value).
func _grab_gems(at: Vector2, r: float) -> void:
	var r2 := r * r
	for k in g_pos.size():
		if g_pull[k] == 0 and g_pos[k].distance_squared_to(at) < r2:
			g_pull[k] = 1
			gems_harvested += 1


## Switch the swarm's order (0 guard, 1 hunt, 2 harvest). False if it's the
## current one, on cooldown, or not Swarm mode.
func set_ally_order(o: int) -> bool:
	if not conv_on or state != "playing" or o < 0 or o >= ORDER_IDS.size() or o == ally_order or order_cd > 0.0:
		return false
	ally_order = o
	_order = bal.conversion.orders[ORDER_IDS[o]]
	order_cd = float(bal.conversion.get("order_switch_s", 1.0))
	order_changes += 1
	for k in e_pos.size():
		if e_team[k] == 1:
			e_dir[k] = Vector2.INF
			e_flash[k] = 0.15
	_emit({"type": "ally_order", "order": ORDER_IDS[o], "pos": p_pos})
	return true


## Enemy shots that hit an ally are absorbed by it (the ally takes the damage).
func _ally_block_shots(i: int, pos: Vector2) -> void:
	var r := e_rad[i] + 6.0
	var r2 := r * r
	var k := s_pos.size() - 1
	while k >= 0:
		if s_pos[k].distance_squared_to(pos) < r2:
			e_hp[i] -= s_dmg[k] * _dmg_mult() * float(_order.get("damage_taken_mult", 1.0))
			e_flash[i] = 0.06
			if e_hp[i] <= 0.0:
				_dead[i] = true
			_emit({"type": "shot_blocked", "pos": s_pos[k]})
			var last := s_pos.size() - 1
			s_pos[k] = s_pos[last]
			s_vel[k] = s_vel[last]
			s_life[k] = s_life[last]
			s_dmg[k] = s_dmg[last]
			s_pos.resize(last)
			s_vel.resize(last)
			s_life.resize(last)
			s_dmg.resize(last)
		k -= 1


## Ally damage multiplier. With conversion.scale_with_hp it grows like enemy
## HP (as the dash does) instead of like enemy damage, so allies stay useful
## late; with might_applies your Enzymes/Potency boost them too.
func _ally_power() -> float:
	var c: Dictionary = bal.conversion
	var p := float(c.ally_damage_mult) * (1.0 + float(stats.get("ally_power", 0.0)) + swarm_power)
	p *= _hp_mult() if c.get("scale_with_hp", false) else _dmg_mult()
	if c.get("might_applies", false):
		p *= 1.0 + float(stats.might)
	p *= float(_order.get("damage_mult", 1.0))
	if outbreak_t > 0.0:
		p *= float(bal.outbreak.get("ally_damage_mult", 1.0))
	return p


func _ally_shot(from: Vector2, dir: Vector2, dmg: float) -> void:
	if b_pos.size() >= int(bal.perf.max_projectiles):
		return
	var c: Dictionary = bal.conversion
	b_pos.append(from)
	b_vel.append(dir * float(c.ally_shot_speed))
	b_dmg.append(dmg)
	b_pierce.append(0)
	b_life.append(float(c.ally_shot_range) / float(c.ally_shot_speed))
	b_rad.append(6.0)
	b_knock.append(60.0)
	b_hits.append({})
	b_ally.append(1)


## Melee between allies and the enemies touching them, on a short tick.
func _update_ally_combat(dt: float) -> void:
	_ally_tick += dt
	var tick := float(bal.conversion.tick_s)
	if _ally_tick < tick:
		return
	_ally_tick -= tick
	var power := _ally_power()
	var hostile_mult := _dmg_mult() * float(_order.get("damage_taken_mult", 1.0))
	var knock := float(_order.get("knock", 40.0))
	for i in e_pos.size():
		if e_team[i] != 1 or e_hp[i] <= 0.0:
			continue
		var hits := query(e_pos[i], e_rad[i] + 2.0)
		if hits.is_empty():
			continue
		var j: int = hits[0]
		var mine: Dictionary = enemy_defs[e_type[i]]
		var theirs: Dictionary = enemy_defs[e_type[j]]
		_src = "allies"
		_damage(j, float(mine.damage) * power * tick, (e_pos[j] - e_pos[i]).normalized() * knock, false)
		_src = "other"
		var taken := float(theirs.damage) * hostile_mult * tick
		if e_elite[j] == 1:
			taken *= float(data.waves.elites.damage_mult)
		e_hp[i] -= taken
		e_flash[i] = 0.06
		if e_hp[i] <= 0.0:
			_dead[i] = true
	_process_dead()


# ===================================================================== dash

## Damage scaled like the enemies' HP so dash upgrades stay relevant late.
## The dash family (Lunge, decoy, Second Wind, Slipstream, abilities) keeps up
## with enemy HP growth within a run and the mode's toughness, but NOT with
## the Virulence ladder (it used to, and hit for ~59,000 at V10 while weapons
## don't scale with Virulence at all).
func _dash_power(base: float) -> float:
	return base * (1.0 + float(stats.might)) * _power_scale()


func _power_scale() -> float:
	return _hp_mult() / _vhp()


## Phagocytosis (balance.devour): a dash swallows every small germ it passes
## through, whatever its HP. Each one heals a little and hands back some of
## the dash's cooldown, both capped per dash. Elites, bosses and big germs
## are too large to swallow (the dash still slips through them).
func _devour_hits() -> void:
	var reach := p_radius + float(_devour.get("reach", 14.0))
	var max_r := float(_devour.get("max_radius", 18.0))
	for i: int in query(p_pos, reach):
		if e_hp[i] <= 0.0 or e_team[i] != 0 or e_elite[i] == 1 or _tbeh[e_type[i]] == BEH_BOSS or e_rad[i] > max_r or e_uid[i] == rift_uid:
			continue
		_swallow(i)


func _swallow(i: int) -> void:
	var at := e_pos[i]
	var prev := _src
	_src = "devour"
	_damage(i, 1.0e6, p_dash_dir * 60.0, false, false)  # >= 1e5: no multipliers, ignores a shield
	_src = prev
	_devour_n += 1
	devoured += 1
	var heal := minf(float(_devour.get("heal", 1.0)), float(_devour.get("max_heal", 8.0)) - _devour_heal)
	if heal > 0.0:
		_devour_heal += heal
		p_hp = minf(p_max_hp, p_hp + heal)
	var cut := minf(float(_devour.get("recharge_per", 0.0)), float(_devour.get("max_recharge", 0.0)) - _devour_cut)
	if cut > 0.0 and p_dash_cd > 0.0:
		_devour_cut += cut
		p_dash_cd = maxf(0.001, p_dash_cd - cut)  # not 0: the charge comes back through the normal tick
	_emit({"type": "devour", "pos": at, "etype": e_type[i], "n": _devour_n})


## Lunge: everything the dash passes through takes damage once per dash.
func _lunge_hits() -> void:
	var dmg := _dash_power(float(stats.get("dash_damage", 0.0)))
	for i: int in query(p_pos, p_radius + 12.0):
		if _dash_hits.has(e_uid[i]):
			continue
		_dash_hits[e_uid[i]] = true
		_damage(i, dmg, p_dash_dir * 260.0)
		if e_hp[i] <= 0.0 and float(stats.get("dash_volatile", 0.0)) > 0.0:
			_volatile[e_uid[i]] = 0


## Afterimage: the decoy pops when it expires, hurting what it lured.
func _decoy_blast() -> void:
	var pl: Dictionary = bal.player
	var dmg := _dash_power(float(pl.decoy_blast_damage) * float(stats.get("dash_decoy", 1.0)))
	for i: int in query(decoy_pos, float(pl.decoy_blast_radius)):
		_damage(i, dmg, (e_pos[i] - decoy_pos).normalized() * 220.0)
	_emit({"type": "nova", "pos": decoy_pos, "radius": float(pl.decoy_blast_radius)})


# ============================================================== The Lab

## The part of enemy HP that Virulence added (1 at V1). Damage that keeps up
## with enemy HP (dash family, Lysis, Volatile) divides it back out.
func _vhp() -> float:
	return maxf(float(bal.get("difficulty", {}).get("virulence_hp_mult", 1.0)), 0.0001)


func _weapons_owned() -> int:
	var n := 0
	for id in owned:
		if upgrade_defs[id].type == "weapon":
			n += 1
	return n


## Free Rerolls (Lab): re-rolls the offers without an ad. Returns false if
## none are left.
func free_reroll() -> bool:
	if free_rerolls <= 0 or state != "levelup":
		return false
	free_rerolls -= 1
	reroll_offers()
	return true


## Recoil (Lab): getting hit blasts nearby germs back.
func _recoil() -> void:
	var lv := float(stats.recoil)
	var r := float(lab_cfg.get("recoil_radius", 110.0)) + float(lab_cfg.get("recoil_radius_per_level", 40.0)) * lv
	var push := float(lab_cfg.get("recoil_knock_per_level", 300.0)) * lv
	var base := float(lab_cfg.get("recoil_damage", 0.0))  # overhaul Lab: it hurts too
	var dmg := _dash_power(base + float(lab_cfg.get("recoil_damage_per_level", 0.0)) * (lv - 1.0)) if base > 0.0 else 0.0
	var prev := _src
	_src = "lab"
	for i: int in query(p_pos, r):
		e_knock[i] += (e_pos[i] - p_pos).normalized() * push
		if dmg > 0.0:
			_damage(i, dmg, Vector2.ZERO)
	_src = prev
	_emit({"type": "recoil", "pos": p_pos, "radius": r})


## Inflammation (overhaul Lab): a hit gives a damage buff for a few seconds
## (level n: lab.tuning inflame_damage[n-1] for inflame_s[n-1]).
func _inflame() -> void:
	var lv := clampi(int(stats.inflame), 1, 3)
	var dm: Array = lab_cfg.get("inflame_damage", [0.4])
	var ds: Array = lab_cfg.get("inflame_s", [3.0])
	_start_inflame(float(dm[mini(lv, dm.size()) - 1]), float(ds[mini(lv, ds.size()) - 1]))


func _start_inflame(mult: float, secs: float) -> void:
	if inflame_t <= 0.0:
		_emit({"type": "inflamed", "pos": p_pos, "s": secs})  # only when it starts (not on every hit)
	inflame_mult = maxf(inflame_mult if inflame_t > 0.0 else 0.0, mult)
	inflame_t = maxf(inflame_t, secs)


## Biofilm breaking (overhaul Lab): a shockwave that hurts and throws germs back.
func _shield_nova() -> void:
	var r := float(lab_cfg.get("shield_nova_radius", 200.0))
	var dmg := _dash_power(float(lab_cfg.get("shield_nova_damage", 40.0)))
	var push := float(lab_cfg.get("shield_nova_knock", 420.0))
	var prev := _src
	_src = "lab"
	for i: int in query(p_pos, r):
		_damage(i, dmg, (e_pos[i] - p_pos).normalized() * push)
	_src = prev
	_emit({"type": "nova", "pos": p_pos, "radius": r})


## Thick Skin ram (overhaul Lab): while invulnerable, germs you touch get hurt
## (every ram_every_s, each germ once per tick).
func _update_ram(dt: float) -> void:
	_ram_t -= dt
	if p_iframes <= 0.0 or _ram_t > 0.0 or p_down > 0.0:
		return
	_ram_t = float(lab_cfg.get("ram_every_s", 0.15))
	var dmg := _dash_power(float(lab_cfg.get("ram_damage", 25.0)))
	var prev := _src
	_src = "lab"
	for i: int in query(p_pos, p_radius + float(lab_cfg.get("ram_radius_pad", 6.0))):
		_damage(i, dmg, (e_pos[i] - p_pos).normalized() * 160.0)
	_src = prev


## Head Start: a second random weapon (not the starting one) at Lv 2.
func _head_start() -> void:
	var pool := []
	for u in upgrade_list:
		if u.type == "weapon" and not owned.has(u.id):
			pool.append(u.id)
	if pool.is_empty():
		return
	head_start_weapon = pool[rng.randi() % pool.size()]
	for k in mini(int(lab_cfg.get("head_start_level", 2)), Upgrades.max_level(upgrade_defs[head_start_weapon])):
		_apply_level(head_start_weapon)


# ============================================================ Side Effects

## Side Effects (balance.side_effects): from from_level on, a level-up may
## also offer one trade-off card (big power + a drawback), at most
## max_per_run per run, never the same twice. Its own random stream, so
## runs that never take one (the bot) play out exactly as before.
func _roll_side_effect() -> void:
	side_offer = ""
	var cfg: Dictionary = bal.get("side_effects", {})
	if not cfg.get("enabled", false) or str(bal.get("mode_id", "")) == "prologue" or tut != null:
		return
	if level < int(cfg.get("from_level", 6)) or side_taken.size() >= int(cfg.get("max_per_run", 2)):
		return
	if _side_rng.randf() >= float(cfg.get("chance", 0.0)):
		return
	var pool := []
	for c in cfg.get("cards", []):
		if not side_taken.has(str(c.id)):
			pool.append(str(c.id))
	if not pool.is_empty():
		side_offer = pool[_side_rng.randi() % pool.size()]


static func side_def(cfg: Dictionary, id: String) -> Dictionary:
	for c in cfg.get("cards", []):
		if str(c.id) == id:
			return c
	return {}


## Takes the offered Side Effect instead of an upgrade (uses up the level).
## Germs already on the field get the new HP/speed drawbacks too.
func choose_side_effect() -> bool:
	if state != "levelup" or side_offer == "":
		return false
	var c := side_def(bal.side_effects, side_offer)
	var old_spd := 1.0 + float(stats.get("enemy_speed", 0.0))
	var old_hp := 1.0 + float(stats.get("enemy_hp", 0.0))
	var old_max := p_max_hp
	for k in c.get("stats", {}):
		side_bonus[k] = float(side_bonus.get(k, 0.0)) + float(c.stats[k])
	side_taken.append(side_offer)
	_recompute_stats()
	if p_max_hp < old_max:
		p_hp = minf(p_hp, p_max_hp)
	elif p_max_hp > old_max:
		p_hp += p_max_hp - old_max
	var ks := (1.0 + float(stats.get("enemy_speed", 0.0))) / old_spd
	var kh := (1.0 + float(stats.get("enemy_hp", 0.0))) / old_hp
	for i in e_pos.size():
		if e_team[i] == 0:
			e_spd[i] *= ks
			e_hp[i] *= kh
			e_maxhp[i] *= kh
	pending_levelups -= 1
	picks += 1
	offers = []
	mutated_offer = ""
	mutation_all = false
	_emit({"type": "side_effect", "id": side_offer})
	side_offer = ""
	state = "playing"
	if pending_levelups > 0:
		_open_levelup()
	return true


# ============================================================ Symptoms

## Symptoms (balance.symptoms, Virulence from_virulence+ in every mode): a
## warning, then a timed event, then a gap. Own random stream, and nothing
## here runs below the threshold, so lower levels play exactly as before.
func _update_symptoms(dt: float) -> void:
	var sc: Dictionary = bal.symptoms
	if sym_state == 0:
		if time < sym_next:
			return
		var events: Array = sc.events
		_sym = events[_sym_rng.randi() % events.size()]
		sym_id = str(_sym.id)
		sym_state = 1
		sym_t = float(sc.get("warn_s", 2.5))
		if sym_id == "antibiotics":
			beam_dir = Vector2.from_angle(_sym_rng.randf() * TAU)
			beam_w = float(_sym.width)
			beam_pos = p_pos - beam_dir * (float(_sym.speed) * float(_sym.s) / 2.0)
		_emit({"type": "symptom_warn", "id": sym_id, "name": str(_sym.name), "desc": str(_sym.get("desc", ""))})
		return
	sym_t -= dt
	if sym_state == 1:
		if sym_t <= 0.0:
			_start_symptom()
		return
	match sym_id:
		"antibiotics":
			beam_pos += beam_dir * float(_sym.speed) * dt
			_beam_hits()
		"burst":
			var waves := int(_sym.get("waves", 1))
			var due := int(floor((1.0 - sym_t / float(_sym.s)) * waves)) + 1
			if _sym_wave < mini(due, waves):
				_sym_wave += 1
				_burst_ring()
	if sym_t <= 0.0:
		_end_symptom()


func _start_symptom() -> void:
	sym_state = 2
	sym_t = float(_sym.s)
	_sym_hit = {}
	_sym_player_hit = false
	_sym_wave = 0
	sym_enemy_speed = float(_sym.get("enemy_speed", 1.0))
	sym_player_speed = float(_sym.get("player_speed", 1.0))
	sym_weapon_speed = float(_sym.get("weapon_speed", 1.0))
	match sym_id:
		"burst":
			_sym_wave = 1
			_burst_ring()
		"bloom":
			for k in int(_sym.get("gems", 0)):
				var a := _sym_rng.randf() * TAU
				var r := sqrt(_sym_rng.randf()) * float(_sym.radius)
				_drop_gem(_valid_spawn(p_pos + Vector2(cos(a), sin(a)) * maxf(r, 60.0)), float(_sym.gem_value))
	_emit({"type": "symptom_start", "id": sym_id, "name": str(_sym.name)})


func _end_symptom() -> void:
	sym_state = 0
	sym_enemy_speed = 1.0
	sym_player_speed = 1.0
	sym_weapon_speed = 1.0
	var sc: Dictionary = bal.symptoms
	sym_next = time + _sym_rng.randf_range(float(sc.get("gap_min_s", 40.0)), float(sc.get("gap_max_s", 60.0)))
	_emit({"type": "symptom_end", "id": sym_id})
	sym_id = ""


## Antibiotics: everything the beam's band crosses is hit once.
func _beam_hits() -> void:
	var half := beam_w / 2.0
	var frac := float(_sym.germ_dmg_frac)
	var prev := _src
	_src = "symptom"
	for i in e_pos.size():
		if e_team[i] != 0 or e_hp[i] <= 0.0 or _sym_hit.has(e_uid[i]):
			continue
		if absf((e_pos[i] - beam_pos).dot(beam_dir)) <= half + e_rad[i]:
			_sym_hit[e_uid[i]] = true
			var m := float(_sym.get("boss_mult", 0.05)) if _tbeh[e_type[i]] == BEH_BOSS else (float(_sym.get("elite_mult", 0.2)) if e_elite[i] == 1 else 1.0)
			_damage(i, e_maxhp[i] * frac * m, beam_dir * 160.0)
	_src = prev
	if not _sym_player_hit and p_down <= 0.0 and absf((p_pos - beam_pos).dot(beam_dir)) <= half + p_radius:
		_sym_player_hit = true
		if p_iframes <= 0.0:
			_hurt(float(_sym.player_dmg), "antibiotics", beam_pos)


## Swarm Burst: a ring of fast germs around you.
func _burst_ring() -> void:
	var n := int(_sym.n)
	var a0 := _sym_rng.randf() * TAU
	for k in n:
		var a := a0 + TAU * k / n
		_add_enemy(str(_sym.enemy), _valid_spawn(p_pos + Vector2(cos(a), sin(a)) * float(_sym.dist)))
		var last := e_pos.size() - 1
		e_spd[last] *= float(_sym.get("speed_mult", 1.0))


## Mutation Lab: one offer (that has 2+ levels left) gives 2 levels at once.
func _pick_mutation() -> void:
	mutated_offer = ""
	mutation_all = false
	if float(stats.get("mutation", 0.0)) <= 0.0:
		return  # only ever from the Lab's keystone (B-015: the campaign used to hand them to everyone)
	var every := int(lab_cfg.get("mutation_every", 0))
	if every > 0:  # overhaul Lab: every Nth level-up mutates every card instead
		mutation_all = _lu_count > 0 and _lu_count % every == 0
		return
	var ok := []
	for id in offers:
		if next_level_of(id) + 1 <= Upgrades.max_level(upgrade_defs[id]):
			ok.append(id)
	if not ok.is_empty():
		mutated_offer = ok[rng.randi() % ok.size()]


## Lysis: each kill bursts for a share of its max HP on germs nearby. Kills
## from a burst are processed next step (so chains can happen, one ring per step).
func _lysis_bursts(lysed: Array) -> void:
	var r := float(lab_cfg.get("lysis_radius", 70.0))
	var prev := _src
	_src = "lysis"
	for b in lysed:
		var at: Vector2 = b[0]
		lysis_bursts += 1
		for k: int in query(at, r):
			_damage(k, float(b[1]), (e_pos[k] - at).normalized() * 120.0, false)
		_emit({"type": "lysis", "pos": at, "radius": r})
	_src = prev


## Second Wind: once per run, a killing blow leaves you at a share of max HP
## and a shockwave throws back and hurts everything nearby.
func _second_wind() -> void:
	second_wind_used = true
	p_hp = p_max_hp * float(stats.second_wind)
	p_iframes = float(lab_cfg.get("second_wind_iframes_s", 2.0))
	var r := float(lab_cfg.get("second_wind_radius", 260.0))
	var dmg := _dash_power(float(lab_cfg.get("second_wind_damage", 60.0)))
	var push := float(lab_cfg.get("second_wind_knock", 520.0))
	var prev := _src
	_src = "lab"
	for i: int in query(p_pos, r):
		_damage(i, dmg, (e_pos[i] - p_pos).normalized() * push)
	_src = prev
	s_pos.clear(); s_vel.clear(); s_life.clear(); s_dmg.clear()
	_emit({"type": "second_wind", "pos": p_pos, "radius": r})
	var sa: Array = lab_cfg.get("second_wind_inflame", [])
	if sa.size() >= 2:  # overhaul Lab: and a burst of Inflammation
		_start_inflame(float(sa[0]), float(sa[1]))
	_emit({"type": "nova", "pos": p_pos, "radius": r})


## Slipstream wake: germs you brush past right after a dash take a hit once.
func _slip_wake() -> void:
	var dmg := _dash_power(float(lab_cfg.get("slip_damage", 14.0)))
	for i: int in query(p_pos, p_radius + float(lab_cfg.get("slip_radius", 26.0))):
		if _slip_hits.has(e_uid[i]):
			continue
		_slip_hits[e_uid[i]] = true
		_damage(i, dmg, p_vel.normalized() * 160.0)


# ============================================================ Skill moves

## In-run buff from the current kill streak tier ("damage", "speed", "haste").
func skill_buff(key: String) -> float:
	if streak_buff < 0:
		return 0.0
	return float(skill.streak_buffs[streak_buff].get(key, 0.0))


func skill_damage_mult() -> float:
	var m := 1.0 + skill_buff("damage")
	if perfect_t > 0.0:
		m *= float(skill.perfect_dodge.get("damage_mult", 1.0))
	if inflame_t > 0.0:
		m *= 1.0 + inflame_mult  # Lab: Inflammation
	return m


## What this dash dodges at the last moment ("" = nothing): a shot about to
## land, a germ about to touch you, an elite's charge or the boss's slam.
func _perfect_threat() -> String:
	var pd: Dictionary = skill.get("perfect_dodge", {})
	if pd.is_empty():
		return ""
	var w := float(pd.get("window_s", 0.2))
	var hit_r := p_radius + 6.0
	for k in s_pos.size():
		var rel := s_pos[k] - p_pos
		var v := s_vel[k]
		var vv := v.length_squared()
		var tc := clampf(-rel.dot(v) / vv, 0.0, w) if vv > 0.0 else 0.0
		if (rel + v * tc).length() < hit_r:
			return "shot"
	if boss_slam == 2 and boss_slam_t <= w * 2.0 and p_pos.distance_to(boss_slam_at) < float(boss_def.get("slam_radius", 120.0)):
		return "slam"
	if _blinks_or_bores(w * 2.0):
		return "burst"
	for i: int in query(p_pos, p_radius + 90.0):
		if e_hp[i] <= 0.0 or e_stun[i] > 0.0:
			continue
		var reach := p_radius + enemy_radius(i) + e_spd[i] * w + 4.0
		if e_affix[i] == AFFIX_IDS.find("charge") and e_aphase[i] == 2:
			reach += 60.0  # a charging elite covers ground fast
		elif rush_phase(i) == RUSH_GO:
			reach += 90.0
		elif _tbeh[e_type[i]] == BEH_LEECH:
			if e_phase[i] == 3:
				continue  # already on you: shaking it off is no dodge
			reach += 40.0 if e_phase[i] == 2 else 0.0  # mid leap
		elif _tbeh[e_type[i]] == BEH_SAC:
			continue  # it never hurts you
		elif _tbeh[e_type[i]] == BEH_MIMIC and e_phase[i] == MIMIC_BITE:
			reach += 40.0
		if float(enemy_defs[e_type[i]].damage) > 0.0 and e_pos[i].distance_to(p_pos) <= reach:
			return "elite" if e_elite[i] == 1 else "contact"
	return ""


## Perfect Dodge: your dash comes back, a shockwave shoves germs away, and
## for a few seconds you hit harder and fire faster.
func _perfect_dodge(cause: String) -> void:
	var pd: Dictionary = skill.perfect_dodge
	perfect_dodges += 1
	perfect_cd = float(pd.get("cooldown_s", 1.5))
	perfect_t = float(pd.get("buff_s", 3.0))
	p_dash_charges = mini(dash_max_charges(), p_dash_charges + int(pd.get("refund", 1)))
	if p_dash_charges >= dash_max_charges():
		p_dash_cd = 0.0
	p_iframes = maxf(p_iframes, float(pd.get("iframes_s", 0.3)))
	var r := float(pd.get("shock_radius", 0.0))
	for i: int in query(p_pos, r):
		var off := e_pos[i] - p_pos
		var resist := 0.85 if (e_elite[i] == 1 or _tbeh[e_type[i]] == BEH_BOSS) else 0.0
		e_knock[i] += off.normalized() * float(pd.get("shock_knock", 400.0)) * (1.0 - resist)
	_emit({"type": "perfect_dodge", "pos": p_pos, "cause": cause, "radius": r})


## Back-to-back dashes: each dash taken within gap_s of being able to dash
## extends the chain; anything slower starts a new one.
func _dash_chain_step() -> void:
	var gap := float(skill.get("overdrive", {}).get("gap_s", 0.0))
	var ready := maxf(_ready_since, _last_dash_t)
	dash_chain = dash_chain + 1 if time - ready <= gap and dash_chain > 0 else 1
	_last_dash_t = time


## Overdrive: very fast and untouchable for a couple of seconds. With the
## Lab's Slipstream its ramming wake stays on the whole time.
func _start_overdrive() -> void:
	var od: Dictionary = skill.overdrive
	overdrive_t = float(od.get("duration_s", 2.5))
	overdrive_cd = float(od.get("cooldown_s", 6.0)) + overdrive_t
	dash_chain = 0
	overdrives += 1
	_od_slip_t = 0.0
	_emit({"type": "overdrive", "pos": p_pos})


func _update_skill(dt: float) -> void:
	perfect_t = maxf(0.0, perfect_t - dt)
	perfect_cd = maxf(0.0, perfect_cd - dt)
	overdrive_cd = maxf(0.0, overdrive_cd - dt)
	if overdrive_t > 0.0:
		overdrive_t -= dt
		p_iframes = maxf(p_iframes, 0.05)  # untouchable
		if float(stats.get("slipstream", 0.0)) > 0.0:
			slip_t = maxf(slip_t, overdrive_t)
			_od_slip_t -= dt
			if _od_slip_t <= 0.0:  # ram the same germs again every so often
				_od_slip_t = float(skill.overdrive.get("slip_refresh_s", 0.3))
				_slip_hits = {}
		if overdrive_t <= 0.0:
			overdrive_t = 0.0
			_emit({"type": "overdrive_end"})


# ================================================== Elite and boss threats

func _roll_affix() -> int:
	var aff: Dictionary = elite_cfg.get("affixes", {})
	if aff.is_empty():
		return AFFIX_NONE
	var total := 0.0
	for id in aff:
		total += float(aff[id].get("weight", 1.0))
	var r := _wave_rng.randf() * total
	for id in aff:
		r -= float(aff[id].get("weight", 1.0))
		if r <= 0.0:
			return AFFIX_IDS.find(id)
	return AFFIX_IDS.find(aff.keys()[0])


func affix_id(i: int) -> String:
	return AFFIX_IDS[e_affix[i]]


func affix2_id(i: int) -> String:
	return AFFIX_IDS[e_affix2[i]]


# ============================================================ Curveballs
# Virulence 4+ rules (crazygamesv3 W6). Only run when balance.curveballs
# names them; every rng call here is behind that, so other runs don't change.

static func _active_affix(a: int) -> bool:
	return a == AFFIX_IDS.find("charge") or a == AFFIX_IDS.find("volley") or a == AFFIX_IDS.find("blink")


## Twin affixes: a second, different affix. Never two windup affixes; the
## windup one (if any) sits in slot 0, where the view and the bot look.
func _twin_affix(k: int) -> void:
	var a1 := e_affix[k]
	if a1 == AFFIX_NONE:
		return
	var a2 := AFFIX_NONE
	for tries in 8:
		var r := _roll_affix()
		if r != a1 and not (_active_affix(a1) and _active_affix(r)):
			a2 = r
			break
	if a2 == AFFIX_NONE:
		for r in range(1, AFFIX_IDS.size()):  # fall back to the first allowed one
			if r != a1 and not (_active_affix(a1) and _active_affix(r)) and elite_cfg.get("affixes", {}).has(AFFIX_IDS[r]):
				a2 = r
				break
	if _active_affix(a2):
		e_affix[k] = a2
		a2 = a1
	e_affix2[k] = a2
	e_atimer2[k] = rng.randf_range(1.0, 2.0)


## Fragments: a small germ bursts into tiny fast ones (no XP).
func _fragments(pos: Vector2) -> void:
	var c := _cb_frag
	for k in int(c.count):
		_add_enemy(str(c.spawn), pos + Vector2.from_angle(rng.randf() * TAU) * 12.0)
		var j := e_pos.size() - 1
		e_cb[j] = CB_FRAG
		e_hp[j] *= float(c.hp_mult)
		e_maxhp[j] = e_hp[j]
		e_spd[j] *= float(c.speed_mult)
	_emit({"type": "fragments", "pos": pos})


## Daughter Cell: at `at` of its HP the Mother Cell splits off an elite
## daughter with a share of the mother's max HP and a fixed affix.
func _spawn_daughter(i: int) -> void:
	daughter_spawned = true
	var c := _cb_daughter
	var pos := e_pos[i] + Vector2.from_angle(rng.randf() * TAU) * (e_rad[i] + 40.0)
	_add_enemy(str(c.enemy), pos, true)
	var k := e_pos.size() - 1
	var hp := maxf(e_hp[k], e_maxhp[i] * float(c.hp_share))
	e_hp[k] = hp
	e_maxhp[k] = hp
	e_rad[k] *= float(c.get("radius_mult", 1.0))
	e_cb[k] |= CB_DAUGHTER
	var fa := AFFIX_IDS.find(str(c.get("affix", "")))
	if fa > 0:
		e_affix[k] = fa
		if e_affix2[k] == fa or (_active_affix(fa) and _active_affix(e_affix2[k])):
			e_affix2[k] = AFFIX_IDS.find("magnet") if fa != AFFIX_IDS.find("magnet") else AFFIX_IDS.find("brood")
	_emit({"type": "daughter_spawn", "pos": pos, "affix": affix_id(k), "affix2": affix2_id(k)})


## Resistance: every check_s the weapon that did the most damage since the
## last check gains `step` resistance (up to `max`); the others lose `decay`.
func _update_resist(dt: float) -> void:
	_resist_t += dt
	var c := _cb_resist
	if _resist_t < float(c.check_s):
		return
	_resist_t = 0.0
	var top := ""
	var best := 0.0
	for id in wstats:
		var dd := float(damage_by.get(id, 0.0)) - float(_resist_prev.get(id, 0.0))
		_resist_prev[id] = float(damage_by.get(id, 0.0))
		if dd > best:
			best = dd
			top = id
	if top == "":
		return
	var before := float(resist.get(top, 0.0))
	for id in resist.keys():
		if id != top:
			resist[id] = maxf(0.0, float(resist[id]) - float(c.decay))
			if resist[id] <= 0.0:
				resist.erase(id)
	resist[top] = minf(float(c.max), before + float(c.step))
	var prev_top := resist_top
	resist_top = ""
	var hi := 0.0
	for id in resist:
		if float(resist[id]) > hi:
			hi = float(resist[id])
			resist_top = id
	if resist_top != prev_top or float(resist[top]) > before:
		_emit({"type": "resist", "weapon": resist_top, "pct": hi})


var _rush_vel := Vector2.ZERO


## Every elite's dash (campaign, Today's Strain): it stops and aims down a drawn
## lane, dashes along it (several times in the later stages), and if none of them
## touched you it stands out of breath for a moment and takes more damage.
## Returns true while the dash decides how it moves (_rush_vel).
func _elite_rush(i: int, pos: Vector2, dir: Vector2, dist: float, cloaked: bool, dt: float) -> bool:
	var uid := e_uid[i]
	if not _rush.has(uid):
		start_rush(uid, rush_cfg)
	var r: Dictionary = _rush[uid]
	var c: Dictionary = r.cfg
	if cloaked and int(r.ph) != RUSH_GO:
		r.ph = RUSH_READY
		return false
	r.t = float(r.t) - dt
	_rush_vel = Vector2.ZERO
	match int(r.ph):
		RUSH_READY:
			if float(r.t) > 0.0 or dist > float(c.range) or e_aphase[i] != 0 or e_phase[i] != 0:
				return false  # (never on top of another windup)
			r.ph = RUSH_AIM
			r.t = float(c.windup_s)
			r.wind = r.t
			r.dir = dir
			r.hit = false
			r.left = _rush_dashes(c) + (int(c.get("rammer_extra", 0)) if affix_id(i) == "charge" or affix2_id(i) == "charge" else 0)
			_emit({"type": "elite_windup", "pos": pos, "kind": "rush"})
		RUSH_AIM:
			if float(r.t) > float(c.lock_s):  # follows you, then holds its line
				r.dir = (r.dir as Vector2).slerp(dir, minf(1.0, dt * float(c.track)))
			if float(r.t) <= 0.0:
				r.ph = RUSH_GO
				r.t = float(c.dash_s)
				r.left = int(r.left) - 1
				_emit({"type": "elite_rush", "pos": pos, "dir": r.dir, "radius": e_rad[i]})
		RUSH_GO:
			_rush_vel = (r.dir as Vector2) * float(c.speed)
			for j: int in query(pos, e_rad[i] + 6.0):  # small germs are bowled out of the way
				if e_elite[j] == 0 and _tbeh[e_type[j]] != BEH_BOSS and e_uid[j] != uid:
					e_knock[j] = (e_pos[j] - pos).normalized() * float(c.shove)
			if float(r.t) <= 0.0:
				var ring := int(c.get("ring", 0))
				for k in ring:
					_enemy_shot(pos, Vector2.from_angle(TAU * k / ring), float(c.ring_speed), float(c.ring_damage))
				if int(r.left) > 0:
					r.ph = RUSH_AIM
					r.t = float(c.again_s)
					r.wind = r.t
					r.dir = dir
				elif bool(r.hit):
					r.ph = RUSH_READY
					r.t = float(c.every_s)
				else:
					r.ph = RUSH_TIRED
					r.t = float(c.tired_s)
					rush_dodged += 1
					_emit({"type": "elite_tired", "pos": pos, "n": rush_dodged})
		RUSH_TIRED:
			if float(r.t) <= 0.0:
				r.ph = RUSH_READY
				r.t = float(c.every_s)
	return true


## Gives an elite its dash (`cfg` = waves.elites.rush, or the Lucky Coin's own).
func start_rush(uid: int, cfg: Dictionary) -> void:
	_rush[uid] = {"ph": RUSH_READY, "t": float(cfg.first_s), "dir": Vector2.RIGHT, "left": 0, "hit": false, "wind": 1.0, "cfg": cfg}


## Dashes in a row: more in the later stages.
func _rush_dashes(c: Dictionary) -> int:
	var by: Array = c.dashes
	return int(by[clampi(int(bal.get("stage", 0)), 0, by.size() - 1)])


## What an elite's dash is doing now (RUSH_*), for damage, the view and the bot.
func rush_phase(i: int) -> int:
	return int(_rush[e_uid[i]].ph) if e_elite[i] == 1 and _rush.has(e_uid[i]) else RUSH_READY


func rush_of(i: int) -> Dictionary:
	return _rush.get(e_uid[i], {})


## An elite's extra threat. Charge and volley are telegraphed (aphase 1 =
## windup, drawn by the view) so the player can react.
## slot 1 = the Twin affixes' second affix: it runs on its own timer
## (e_atimer2, swapped in) and is never a second charge/volley, so the shared
## windup state (e_aphase/e_adir) only ever belongs to one affix.
func _elite_affix(i: int, pos: Vector2, dir: Vector2, dist: float, vel: Vector2, dt: float, slot: int = 0) -> Vector2:
	if slot == 1:
		var tmp := e_atimer[i]
		e_atimer[i] = e_atimer2[i]
		var aff := e_affix[i]
		e_affix[i] = e_affix2[i]
		vel = _elite_affix(i, pos, dir, dist, vel, dt)
		e_affix[i] = aff
		e_atimer2[i] = e_atimer[i]
		e_atimer[i] = tmp
		return vel
	var id: String = AFFIX_IDS[e_affix[i]]
	var c: Dictionary = elite_cfg.affixes.get(id, {})
	e_atimer[i] -= dt
	match id:
		"charge":
			if not rush_cfg.is_empty():
				return vel  # its dash is the one every elite has here, with one more in a row
			match e_aphase[i]:
				0:
					if e_atimer[i] <= 0.0 and dist < float(c.range):
						e_aphase[i] = 1
						e_atimer[i] = float(c.windup_s)
						e_adir[i] = dir
						_emit({"type": "elite_windup", "pos": pos, "kind": id})
				1:
					vel = Vector2.ZERO
					if e_atimer[i] <= 0.0:
						e_aphase[i] = 2
						e_atimer[i] = float(c.dash_s)
				2:
					vel = e_adir[i] * float(c.dash_speed)
					if e_atimer[i] <= 0.0:
						e_aphase[i] = 0
						e_atimer[i] = float(c.every_s)
		"volley":
			match e_aphase[i]:
				0:
					if e_atimer[i] <= 0.0 and dist < float(c.range):
						e_aphase[i] = 1
						e_atimer[i] = float(c.windup_s)
						_emit({"type": "elite_windup", "pos": pos, "kind": id})
				1:
					vel *= 0.3
					if e_atimer[i] <= 0.0:
						e_aphase[i] = 0
						e_atimer[i] = float(c.every_s)
						_fan(pos, dir, int(c.shots), deg_to_rad(float(c.spread_deg)), float(c.shot_speed), float(c.shot_damage))
		"brood":
			if e_atimer[i] <= 0.0:
				e_atimer[i] = float(c.every_s)
				if hostile_count() < int(data.waves.max_alive) + 40:
					for k in int(c.count):
						_add_enemy(str(c.spawn), pos + Vector2.from_angle(rng.randf() * TAU) * (e_rad[i] + 14.0))
					_emit({"type": "elite_brood", "pos": pos})
		"blink":
			match e_aphase[i]:
				0:
					if e_atimer[i] <= 0.0 and dist < float(c.range):
						e_aphase[i] = 1
						e_atimer[i] = float(c.windup_s)
						e_adir[i] = _in_dish(p_pos + p_vel * float(c.lead_s) + Vector2.from_angle(rng.randf() * TAU) * float(c.beside), e_rad[i])  # where it will be
						_emit({"type": "elite_windup", "pos": pos, "kind": id})
				1:
					vel = Vector2.ZERO
					if e_atimer[i] <= 0.0:
						e_aphase[i] = 2
						e_atimer[i] = float(c.pause_s)
						vel = (e_adir[i] - pos) / dt  # there in one step
						_emit({"type": "elite_blink", "pos": pos, "to": e_adir[i], "etype": e_type[i], "radius": e_rad[i], "r": float(c.hit_r)})
						if p_down <= 0.0 and p_iframes <= 0.0 and p_dash_t <= 0.0 and p_pos.distance_to(e_adir[i]) < float(c.hit_r) + p_radius * 0.5:
							_hurt(float(c.damage), "blinker", e_adir[i])
				2:
					vel = Vector2.ZERO
					if e_atimer[i] <= 0.0:
						e_aphase[i] = 0
						e_atimer[i] = float(c.every_s)
		"magnet":
			var r := float(c.radius)
			if dist < r and dist > 1.0:
				p_pull += -dir * float(c.pull) * (1.0 - 0.5 * dist / r)
	return vel


## The Mother Cell: hunts you (hunt_mult), drags you in (pull), aims spreads,
## and by HP phase adds a telegraphed slam (then a ring of shots + minions)
## and, in phase 3, a spiral stream and more speed.
func _boss_threat(i: int, d: Dictionary, pos: Vector2, dir: Vector2, dist: float, vel: Vector2, dt: float) -> Vector2:
	var f := e_hp[i] / maxf(e_maxhp[i], 1.0)
	var pa: Array = d.phase_at
	var ph := 1 if f > float(pa[0]) else (2 if f > float(pa[1]) else 3)
	if ph != boss_phase:
		boss_phase = ph
		_emit({"type": "boss_phase", "phase": ph, "pos": pos})
		if int(_boss_fight.get("phase_chest_items", 0)) > 0 and e_hp[i] > 0.0:  # campaign: no elites in her fight, so she drops the chests (not from a killing blow)
			_drop_chest(pos - (p_pos - pos).normalized().orthogonal() * (e_rad[i] + 150.0), int(_boss_fight.phase_chest_items))  # beside her, off her path to you (critic round 6: she walked over it)
		var ps: Dictionary = _boss_fight.get("phase_spawn", {})
		if not ps.is_empty() and enemy_idx.has(str(ps.enemy)) and e_hp[i] > 0.0:  # a phase break: she sheds a ring of fodder that pops into gems (round 5 critic: the fight paid nothing)
			var n := int(ps.count)
			for k in n:
				_add_enemy(str(ps.enemy), _valid_spawn(pos + Vector2.from_angle(TAU * k / n) * (e_rad[i] + 40.0)))
	if boss_sig == 3:  # staggered after her signature move (or the Mother Cell's slam): no pull, no shots, no moving
		return _boss_signature(i, d.get("sig", {}), ph, pos, dir, dist, vel, dt)
	var pulls: Array = d.pull
	if dist < float(d.pull_radius) and dist > 1.0:
		p_pull += -dir * float(pulls[ph - 1])
	if ph == 3:
		vel *= float(d.phase3_speed_mult)
	# Aimed spread.
	_boss_aim_t -= dt
	if _boss_aim_t <= 0.0:
		_boss_aim_t = float(d.aim_every_s)
		_fan(pos, dir, int(d.aim_shots), deg_to_rad(float(d.aim_spread_deg)), float(d.aim_speed), float(d.shot_damage))
	if d.has("sig"):
		vel = _boss_signature(i, d.sig, ph, pos, dir, dist, vel, dt)
	# Slam (phase 2+): windup on your spot, leap, land in a ring of shots.
	elif ph >= 2:
		match boss_slam:
			0:
				_boss_slam_cd -= dt
				if _boss_slam_cd <= 0.0:
					boss_slam = 1
					boss_slam_t = float(d.slam_windup_s)
					boss_slam_at = p_pos
					_sig_hp0 = p_hp
					_emit({"type": "boss_windup", "pos": boss_slam_at, "radius": float(d.slam_radius)})
			1:
				vel = Vector2.ZERO
				boss_slam_t -= dt
				if boss_slam_t <= 0.0:
					boss_slam = 2
					boss_slam_t = float(d.slam_s)
			2:
				var to := boss_slam_at - pos
				vel = to / maxf(boss_slam_t, dt)
				boss_slam_t -= dt
				if boss_slam_t <= 0.0:
					boss_slam = 0
					_boss_slam_cd = float(d.slam_every_s)
					var clean := float(_boss_fight.get("stagger_s", 0.0)) > 0.0 and p_hp >= _sig_hp0 - p_max_hp * float(_boss_fight.get("stagger_hp_slack", 0.0)) - 0.01
					var n := int(d.slam_shots) / (2 if clean else 1)  # a dodged slam: half the ring and no grunts, so the opening reads as one (critic round 9)
					for k in n:
						var a := TAU * k / n
						_enemy_shot(boss_slam_at, Vector2(cos(a), sin(a)), float(d.shot_speed), float(d.shot_damage))
					for k in (0 if clean else int(d.slam_spawn_count)):
						_add_enemy(str(d.slam_spawn), boss_slam_at + Vector2.from_angle(TAU * k / maxf(float(d.slam_spawn_count), 1.0)) * (e_rad[i] + 30.0))
					_emit({"type": "boss_slam", "pos": boss_slam_at, "radius": float(d.slam_radius)})
					var stg := float(_boss_fight.get("stagger_s", 0.0))
					if stg > 0.0 and p_hp >= _sig_hp0 - p_max_hp * float(_boss_fight.get("stagger_hp_slack", 0.0)) - 0.01:  # round 9: the Mother Cell is open after a dodged slam too (stage 1 teaches it)
						boss_sig = 3
						boss_sig_t = stg
						_emit({"type": "boss_opening", "pos": boss_slam_at, "s": stg})
	# Spiral stream (phase 3).
	if ph == 3:
		_boss_spiral_t -= dt
		if _boss_spiral_t <= 0.0:
			_boss_spiral_t = float(d.spiral_every_s)
			_boss_spiral_a += float(d.spiral_step)
			for k in 2:
				var a := _boss_spiral_a + PI * k
				_enemy_shot(pos, Vector2(cos(a), sin(a)), float(d.shot_speed), float(d.shot_damage))
	return vel


func _fan(pos: Vector2, dir: Vector2, n: int, spread: float, speed: float, dmg: float) -> void:
	for k in n:
		var a := spread * ((k / float(maxi(n - 1, 1))) - 0.5) if n > 1 else 0.0
		_enemy_shot(pos, dir.rotated(a), speed, dmg)


## Timed modes: lulls (thin spawns) then surges (waves.lulls). Emits
## "lull" / "surge" / "lull_end" when the state changes.
func _update_lull() -> void:
	var st := 0
	var m := 1.0
	for l in data.waves.get("lulls", []):
		var a := float(l.at)
		if time >= a and time < a + float(l.s):
			st = 1
			m = float(l.mult)
		elif time >= a + float(l.s) and time < a + float(l.s) + float(l.get("surge_s", 0.0)):
			st = 2
			m = float(l.get("surge_mult", 1.0))
	if not _entrance.is_empty() and (boss_index >= 0 or boss_arrive_t > 0.0 or (boss_due_t() > 0.0 and boss_due_t() - time < 12.0 and not boss_killed)):
		st = 0  # campaign: no lull or horde around her arrival and fight (critic round 9: HORDE INCOMING! 5 s into the first boss fight)
		m = 1.0
	if st != lull:
		lull = st
		_emit({"type": ["lull_end", "lull", "surge"][st]})
	director.lull_mult = m


# ============================================================ Organs

## Campaign stages (data/stages.json `hazard`, merged as bal.hazard): the
## organ's own hazard, plus the hazards a stage boss's signature leaves.
## flow = Bloodstream's current (turns every shift_every_s); mucus = slow
## patches (the Lungs); acid = pools that hurt everything inside (the Gut);
## zap = telegraphed synapse lines (the Brain). Own random stream.
# ------------------------------------------------------------- organ traits
# Each campaign organ's own germ (balance.trait; stages.json "trait"): germs
# of the usual types that carry one extra rule. Its own RNG stream.

## The first germ with the organ's rule that comes near enough to see: the
## card introduces it then (at spawn it was still off screen).
func _tell_trait() -> void:
	if _trait_told:
		return
	for i in e_cb.size():
		if e_cb[i] >= CB_CLOT and e_pos[i].distance_squared_to(p_pos) < 330.0 * 330.0:
			_trait_told = true
			_emit({"type": "trait_seen", "id": str(trait_cfg.id), "pos": e_pos[i]})
			return


# ------------------------------------------------------------- New germs
# The campaign's bigger germ list (docs/NEXT_LEVEL_PLAN.md step 2): Colony,
# Leech, Egg Sac and the Burster elite. Only stages spawn them (stages.json
# `germs`), so every other mode and build plays as before.

## A germ with a name card (enemies.json `card`) is introduced when the first
## one of the run is near enough to see.
func _tell_germs() -> void:
	for t: int in _meet:
		if _meet[t]:
			continue
		for i in e_type.size():
			if e_type[i] == t and (e_team[i] == 0 or _tbeh[t] == BEH_BORER) and e_pos[i].distance_squared_to(p_pos) < 340.0 * 340.0:
				_meet[t] = true
				_emit({"type": "germ_seen", "id": enemy_defs[t].id, "name": enemy_defs[t].name, "card": enemy_defs[t].card, "pos": e_pos[i]})
				return


func _alive_of(t: int) -> int:
	var n := 0
	for i in e_type.size():
		if e_type[i] == t and e_team[i] != 1:
			n += 1
	return n


## `n` germs thrown out of `pos` in all directions. Skipped when the dish is
## already packed, so chains of pops can't snowball past the crowd limits.
func _burst_out(id: String, pos: Vector2, n: int, push: float, from_r: float, speed_mult: float = 1.0, flags: int = 0) -> void:
	n = mini(n, int(data.waves.max_alive) + 20 - hostile_count())
	if n <= 0 or not enemy_idx.has(id):
		return
	var a0 := rng.randf() * TAU
	for k in n:
		var dir := Vector2.from_angle(a0 + TAU * k / n + rng.randf_range(-0.2, 0.2))
		_add_enemy(id, _in_dish(pos + dir * from_r * 0.6, 10.0))
		var j := e_pos.size() - 1
		e_knock[j] = dir * push * rng.randf_range(0.8, 1.2)
		e_spd[j] *= speed_mult
		e_cb[j] |= flags


## One step of a Leech on your membrane: it rides along until you dash, it has
## drunk for `cling_s`, or it loses you. False = it let go (moves as usual).
func _leech_cling(i: int, dt: float, cloaked: bool) -> bool:
	var d: Dictionary = enemy_defs[e_type[i]]
	e_timer[i] -= dt
	var lost := p_radius + e_rad[i] + 60.0
	if p_dash_t > 0.0 or p_down > 0.0 or cloaked or e_stun[i] > 0.0 or e_timer[i] <= 0.0 or e_pos[i].distance_squared_to(p_pos) > lost * lost:
		e_phase[i] = 0
		e_timer[i] = float(d.dash_cooldown_s)
		e_stun[i] = maxf(e_stun[i], 0.8)
		e_knock[i] = e_dir[i] * 420.0
		return false
	e_pos[i] = p_pos + e_dir[i] * (p_radius + float(d.cling_dist))
	e_knock[i] = Vector2.ZERO
	e_flash[i] = maxf(0.0, e_flash[i] - dt)
	e_hitcd[i] = maxf(0.0, e_hitcd[i] - dt)
	leech_n += 1
	_leech_drain += float(d.drain)
	return true


## What the clinging Leeches cost you this step: speed, and health that ignores
## the hit immunity but never takes your last point (a germ's hit does that).
func _leech_feed(dt: float) -> void:
	if leech_n <= 0:
		leech_slow = 1.0
		return
	var d: Dictionary = enemy_defs[enemy_idx.leech]
	leech_slow = 1.0 - minf(float(d.cling_slow) * leech_n, 0.45)
	if cheat_god or bal.get("debug", {}).get("invincible", false) or _cure_t >= 0.0 or p_hp <= 1.0:
		return
	var a := _leech_drain * dt * float(bal.get("difficulty", {}).get("damage_taken_mult", 1.0)) * _dmg_mult()
	a *= (1.0 - clampf(float(stats.armor), 0.0, 0.8)) * (1.0 + float(stats.get("dmg_taken", 0.0)))
	if outbreak_t > 0.0:
		a *= float(bal.outbreak.get("damage_taken_mult", 1.0))
	a = minf(a, p_hp - 1.0)
	p_hp -= a
	leech_drunk += a
	_leech_tick -= dt
	if _leech_tick <= 0.0:
		_leech_tick = 0.5
		_emit({"type": "leech_drink", "n": leech_n})


## Borer: on the floor it is slow and dizzy (kill it then); it digs in, comes
## after you under the floor where nothing reaches it, stops where you are
## heading and bursts up. Turn away from the ripple and it hits nothing.
func _borer(i: int, d: Dictionary, pos: Vector2, dist: float, dir: Vector2, spd: float, dt: float) -> Vector2:
	e_timer[i] -= dt
	match e_phase[i]:
		BORE_UP:
			if e_timer[i] <= 0.0:
				e_phase[i] = BORE_DIG
				e_timer[i] = float(d.dig_s)
				_emit({"type": "borer_dig", "pos": pos})
			return dir * spd
		BORE_DIG:
			if e_timer[i] <= 0.0:
				e_phase[i] = BORE_UNDER
				e_timer[i] = float(d.under_s)
				e_team[i] = TEAM_HIDDEN
				e_plague[i] = 0.0
		BORE_UNDER:
			if e_timer[i] <= 0.0 and dist < float(d.strike_dist):  # it always travels a moment first
				var aim := p_pos + p_vel * float(d.lead_s)
				e_phase[i] = BORE_WARN
				e_timer[i] = float(d.warn_s)
				e_dir[i] = pos + (aim - pos).limit_length(float(d.strike_dist))
				_emit({"type": "borer_warn", "pos": e_dir[i]})
				return Vector2.ZERO
			return dir * minf(float(d.under_speed) * _v_speed, dist / maxf(dt, 0.001))
		BORE_WARN:
			if e_timer[i] > 0.0:
				return (e_dir[i] - pos) * 9.0  # slides the last bit to its mark
			e_phase[i] = BORE_UP
			e_timer[i] = float(d.surface_s)
			e_team[i] = 0
			e_stun[i] = float(d.dizzy_s)
			e_knock[i] = ((pos - p_pos).normalized() if pos.distance_squared_to(p_pos) > 4.0 else Vector2.RIGHT) * 330.0  # tumbles out beside you, where you can see it
			_emit({"type": "borer_up", "pos": pos, "radius": float(d.burst_r), "color": d.color})
			if p_down <= 0.0 and p_iframes <= 0.0 and p_dash_t <= 0.0 and p_pos.distance_to(pos) < float(d.burst_r) + p_radius * 0.5:
				_hurt(float(d.burst), "borer", pos)
			for k: int in query(pos, float(d.burst_r)):  # it throws the others about too
				if k != i:
					e_knock[k] += (e_pos[k] - pos).normalized() * 260.0 * (1.0 - float(enemy_defs[e_type[k]].get("knock_resist", 0.0)))
	return Vector2.ZERO


## Mimic: a pickup that shuffles closer when you leave it alone. Step up to it
## and it shows its teeth, lunges once, and is out of breath: step back, then
## take the pickup it was pretending to be.
func _mimic(i: int, d: Dictionary, pos: Vector2, dist: float, dir: Vector2, spd: float, dt: float) -> Vector2:
	e_timer[i] -= dt
	match e_phase[i]:
		MIMIC_SIT:
			if dist < float(d.wake_r) and p_down <= 0.0:
				e_team[i] = 0
				mimics_woken += 1
				_emit({"type": "mimic_wake", "pos": pos})
				_mimic_aim(i, d, pos)
			elif e_timer[i] <= 0.0 and dist > float(d.wake_r) * 1.6:  # a little hop while you look elsewhere
				if e_timer[i] < -float(d.hop_s):
					e_timer[i] = float(d.hop_every_s)
				return dir * float(d.hop_speed)
			return Vector2.ZERO
		MIMIC_WAKE:
			if e_timer[i] <= 0.0:
				e_phase[i] = MIMIC_BITE
				e_timer[i] = float(d.dash_s)
			return Vector2.ZERO
		MIMIC_BITE:
			if e_timer[i] <= 0.0:
				e_phase[i] = MIMIC_REST
				e_timer[i] = float(d.rest_s)
			return e_dir[i] * float(d.dash_speed)
		MIMIC_REST:
			if e_timer[i] <= 0.0 and dist < float(d.dash_range):
				_mimic_aim(i, d, pos)
	return dir * spd * (0.25 if e_timer[i] > float(d.rest_s) * 0.35 else 1.0)


func _mimic_aim(i: int, d: Dictionary, pos: Vector2) -> void:
	e_phase[i] = MIMIC_WAKE
	e_timer[i] = float(d.windup_s)
	e_dir[i] = (p_pos + p_vel * float(d.lead_s) - pos).normalized()


## The pickup a Mimic looks like (and drops): PICKUP_KINDS index.
func mimic_kind(i: int) -> int:
	return e_uid[i] % PICKUP_KINDS.size()


## Hoarder: wants your gems, not you. It eats loose ones, swells and slows
## down, runs when you come near, and leaves with the lot after `stay_s`.
## e_adir.x = the XP it holds (y > 0: no chest), e_atimer = how long it stays.
func _hoarder(i: int, d: Dictionary, pos: Vector2, dist: float, dir: Vector2, spd: float, dt: float) -> Vector2:
	e_atimer[i] -= dt
	if e_atimer[i] <= 0.0:
		if e_phase[i] == 0:
			e_phase[i] = 1
			_emit({"type": "hoarder_leave", "pos": pos, "xp": e_adir[i].x})
		elif e_atimer[i] <= -float(d.leave_s):
			e_phase[i] = 4  # _process_dead lets it go
			e_hp[i] = 0.0
			_dead[i] = true
		return Vector2.ZERO
	var fat := clampf(e_adir[i].x / float(d.full_xp), 0.0, 1.0)
	e_rad[i] = float(d.radius) * lerpf(1.0, float(d.swell), fat)
	spd *= lerpf(1.0, float(d.fat_speed), fat)
	var reach := e_rad[i] + 12.0
	e_timer[i] -= dt
	if e_timer[i] <= 0.0:
		e_timer[i] = 0.2
		var best := float(d.seek_r) ** 2
		var goal := Vector2.INF
		for k in range(g_pos.size() - 1, -1, -1):
			if g_pull[k] == 1:
				continue
			var d2 := g_pos[k].distance_squared_to(pos)
			if d2 < reach * reach:
				e_adir[i].x += g_val[k]
				_emit({"type": "hoarder_eat", "pos": g_pos[k]})
				_take_gem(k)
			elif d2 < best and g_pos[k].distance_squared_to(p_pos) > 90.0 * 90.0:
				best = d2
				goal = g_pos[k]
		if dist < float(d.flee_r):
			var side := 0.5 if e_uid[i] % 2 == 0 else -0.5
			e_dir[i] = (-dir).rotated(side)  # away and round, so it stays on the screen
		elif goal != Vector2.INF:
			e_dir[i] = (goal - pos).normalized()
		else:
			e_dir[i] = dir.orthogonal() if dist < 420.0 else dir
	return e_dir[i] * spd


## Removes a gem from the floor (swap-remove, like picking it up).
func _take_gem(i: int) -> void:
	var last := g_pos.size() - 1
	g_pos[i] = g_pos[last]
	g_val[i] = g_val[last]
	g_pull[i] = g_pull[last]
	g_born[i] = g_born[last]
	g_pos.resize(last)
	g_val.resize(last)
	g_pull.resize(last)
	g_born.resize(last)


## What a dead Mimic or Hoarder leaves: the real pickup, or all it ate and more.
func _rob(i: int, d: Dictionary, pos: Vector2) -> void:
	if _tbeh[e_type[i]] == BEH_MIMIC:
		i_pos.append(pos)
		i_kind.append(mimic_kind(i))
		return
	hoarders_caught += 1
	var total := e_adir[i].x * float(d.pay_mult) + float(d.pay_bonus)
	var n := clampi(ceili(total / 3.0), 4, 12)
	for k in n:
		_drop_gem(pos + Vector2.from_angle(TAU * k / n) * (24.0 + 10.0 * (k % 3)), total / n)
	if int(d.get("chest_items", 0)) > 0 and e_adir[i].y == 0.0:  # (a heist's helpers carry none)
		_drop_chest(pos, int(d.chest_items))
	_emit({"type": "hoarder_caught", "pos": pos, "xp": total, "radius": e_rad[i]})


## Is something about to come up or appear right where you are (Perfect Dodge)?
func _blinks_or_bores(w: float) -> bool:
	for i in e_pos.size():
		if e_team[i] == TEAM_HIDDEN and e_phase[i] == BORE_WARN and _tbeh[e_type[i]] == BEH_BORER:
			if e_timer[i] <= w and p_pos.distance_to(e_dir[i]) < float(enemy_defs[e_type[i]].burst_r):
				return true
		elif e_aphase[i] == 1 and e_atimer[i] <= w and affix_id(i) == "blink" and p_pos.distance_to(e_adir[i]) < float(elite_cfg.affixes.blink.hit_r):
			return true
	return false


## Worms and linked pairs arrive as groups, never during the boss fight.
func _update_trait(dt: float) -> void:
	_wire_damage()
	_tell_trait()
	var id := str(trait_cfg.get("id", ""))
	if (id != "worm" and id != "linked") or tut != null or cheat_no_spawn or def_on:
		return
	if time < float(trait_cfg.get("first_s", 15.0)) or boss_index >= 0 or boss_arrive_t > 0.0 or boss_killed:
		return
	_trait_t -= dt
	if _trait_t > 0.0:
		return
	_trait_t = float(trait_cfg.get("every_s", 18.0)) * _trait_rng.randf_range(0.85, 1.15)
	var kind := str(trait_cfg.get("enemy", "grunt"))
	if not enemy_idx.has(kind) or hostile_count() >= int(data.waves.max_alive):
		return
	var at := p_pos + _ring_offset(_trait_rng.randf() * TAU)
	var away := (at - p_pos).normalized()
	if id == "worm":
		var prev := -1
		for k in int(trait_cfg.get("count", 9)):
			_add_enemy(kind, at + away * 24.0 * k)
			var i := e_pos.size() - 1
			e_cb[i] |= CB_WORM
			if prev >= 0:
				e_lead[e_uid[i]] = prev
			prev = e_uid[i]
		return
	var side := away.orthogonal() * float(trait_cfg.get("gap", 220.0)) * 0.5
	for k in int(trait_cfg.get("pairs", 2)):
		var c := at + away * 90.0 * k
		_add_enemy(kind, c + side)
		var a := e_pos.size() - 1
		_add_enemy(kind, c - side)
		var b := e_pos.size() - 1
		e_cb[a] |= CB_LINK
		e_cb[b] |= CB_LINK
		e_link[e_uid[a]] = e_uid[b]
		e_link[e_uid[b]] = e_uid[a]


## A worm segment trails the one ahead (its head weaves); a linked germ keeps
## its partner at arm's length, so the wire stays stretched.
func _trait_velocity(i: int, pos: Vector2, vel: Vector2, spd: float) -> Vector2:
	var uid := e_uid[i]
	if e_cb[i] & CB_WORM:
		var lead: int = _uid_at.get(e_lead.get(uid, -1), -1)
		if lead >= 0 and lead < e_uid.size() and e_uid[lead] == e_lead.get(uid, -1):
			var to := e_pos[lead] - pos
			var d := to.length()
			return to / maxf(d, 0.001) * spd * (1.35 if d > 24.0 else 0.5)
		return vel.rotated(sin(time * 3.0 + uid) * float(trait_cfg.get("weave", 0.8)))
	var other: int = _uid_at.get(e_link.get(uid, -1), -1)
	if other >= 0 and other < e_uid.size() and e_uid[other] == e_link.get(uid, -1):
		var off := pos - e_pos[other]
		var d := off.length()
		if d < float(trait_cfg.get("gap", 220.0)):
			return vel + off / maxf(d, 0.001) * spd * 0.7
	return vel


## The live wires: touching one hurts (the usual hit immunity paces it). Also
## rebuilds the uid lookup and forgets germs that are gone.
func _wire_damage() -> void:
	_uid_at.clear()
	if e_lead.is_empty() and e_link.is_empty():
		return
	for i in e_uid.size():
		if e_cb[i] & (CB_WORM | CB_LINK):
			_uid_at[e_uid[i]] = i
	for uid in e_lead.keys():
		if not _uid_at.has(uid):
			e_lead.erase(uid)
	var half := float(trait_cfg.get("wire_w", 12.0)) + p_radius * 0.5
	for uid in e_link.keys():
		var a: int = _uid_at.get(uid, -1)
		var b: int = _uid_at.get(e_link.get(uid, -1), -1)
		if a < 0 or b < 0:
			e_link.erase(uid)
			continue
		if e_pos[a].distance_to(e_pos[b]) > float(trait_cfg.get("gap", 220.0)) * 2.5:  # one was left behind and respawned: no wire across the screen
			e_link.erase(e_link[uid])
			e_link.erase(uid)
			continue
		if uid > e_link[uid] or p_dash_t > 0.0 or p_iframes > 0.0 or p_down > 0.0:
			continue
		var seg := e_pos[b] - e_pos[a]
		var t := clampf((p_pos - e_pos[a]).dot(seg) / maxf(seg.length_squared(), 1.0), 0.0, 1.0)
		if p_pos.distance_squared_to(e_pos[a] + seg * t) < half * half:
			_hurt(float(trait_cfg.get("wire_dmg", 9.0)), "wire", e_pos[a] + seg * t)


## Popping a platelet leaves a clot; popping a puffer arms a burst where it was.
func _trait_death(flags: int, pos: Vector2) -> void:
	if flags & CB_CLOT and _hz_count(HZ_SLOW) < int(trait_cfg.get("max", 9)):
		add_hazard(HZ_SLOW, pos, pos, float(trait_cfg.get("radius", 55.0)), 0.3, float(trait_cfg.get("life_s", 6.0)), 0.0, float(trait_cfg.get("slow", 0.55)))
	if flags & CB_PUFF:
		add_hazard(HZ_BURST, pos, pos, float(trait_cfg.get("radius", 80.0)), float(trait_cfg.get("warm_s", 0.8)), 0.0, float(trait_cfg.get("dmg", 10.0)), float(trait_cfg.get("germ_frac", 0.35)))


func _update_organ(dt: float) -> void:
	var kind := str(org.get("kind", ""))
	if kind == "flow":
		_flow_t -= dt
		if _flow_t <= 0.0:
			_flow_t = float(org.get("shift_every_s", 20.0))
			_flow_to = flow_angle + _org_rng.randf_range(0.6, 1.6) * PI * (1.0 if _org_rng.randf() < 0.5 else -1.0)
			_emit({"type": "flow_shift", "dir": Vector2.from_angle(_flow_to)})
		flow_angle = rotate_toward(flow_angle, _flow_to, dt * float(org.get("turn_rate", 0.6)))
		var strength := float(org.get("flow", 40.0)) * minf(1.0, time / 6.0)
		flow = Vector2.from_angle(flow_angle) * strength
	elif kind != "" and time >= float(org.get("first_s", 15.0)) - 0.01 and tut == null and not (boss_index >= 0 and not bool(_boss_fight.get("hazards", true))):
		_hz_t -= dt
		if _hz_t <= 0.0:
			_hz_t = float(org.get("every_s", 6.0)) * _org_rng.randf_range(0.8, 1.2)
			_organ_spawn(kind)
	_update_hazards(dt)


## When the stage boss is due (her waves event), or -1 (cached).
var _boss_due := -2.0


func boss_due_t() -> float:
	if not dm.is_empty():
		return dm_boss_t
	if _boss_due == -2.0:
		_boss_due = -1.0
		for ev in data.waves.get("events", []):
			if str(ev.enemy) == "boss":
				_boss_due = float(ev.t)
	return _boss_due


## Where the Bloodstream current is turning to (the view's chevrons).
func flow_target() -> float:
	return _flow_to


func _organ_spawn(kind: String) -> void:
	var rr: Array = org.get("radius", [80, 120])
	var near: Array = org.get("near", [120, 360])
	var aim := p_move if p_move.length_squared() > 0.04 else Vector2.from_angle(_org_rng.randf() * TAU)
	match kind:
		"mucus", "acid":
			if _hz_count(HZ_SLOW if kind == "mucus" else HZ_ACID) >= int(org.get("max", 5)):
				return
			# Off to the side of where you are going, never on the spot you will
			# reach while it is announced (critic round 1: pools went live under you).
			var r := _org_rng.randf_range(float(rr[0]), float(rr[1]))
			var ahead := p_pos + p_vel * float(org.get("warm_s", 1.0))
			var at := p_pos
			for attempt in 8:
				var a := aim.angle() + _org_rng.randf_range(0.5, 1.6) * (1.0 if _org_rng.randf() < 0.5 else -1.0)
				at = p_pos + Vector2.from_angle(a) * _org_rng.randf_range(float(near[0]), float(near[1]))
				if at.distance_to(ahead) > r + 40.0 + p_radius and at.distance_to(p_pos) > r + 40.0 + p_radius:
					break
			if kind == "mucus":
				add_hazard(HZ_SLOW, at, at, r, float(org.get("warm_s", 1.0)), float(org.get("life_s", 14.0)), 0.0, float(org.get("slow", 0.5)))
			else:
				add_hazard(HZ_ACID, at, at, r, float(org.get("warm_s", 1.2)), float(org.get("life_s", 9.0)), float(org.get("dmg", 7.0)), float(org.get("germ_frac", 0.12)))
		"zap":
			var n := int(org.get("count", 1))
			for k in n:
				if _hz_count(HZ_ZAP) >= int(org.get("max", 3)):
					return
				var c := p_pos + Vector2.from_angle(_org_rng.randf() * TAU) * _org_rng.randf_range(0.0, float(org.get("off", 140.0)))
				var dir := Vector2.from_angle(_org_rng.randf() * TAU)
				var half := float(org.get("len", 900.0)) / 2.0
				add_hazard(HZ_ZAP, c - dir * half, c + dir * half, float(org.get("width", 34.0)), float(org.get("warm_s", 1.2)), 0.0, float(org.get("dmg", 16.0)), float(org.get("germ_frac", 0.5)))


## Adds a hazard (organ or boss). `warm` = telegraph seconds, `life` = seconds
## once live (burst/zap fire once at the end of the telegraph), `fx` = slow
## mult (slow) or share of a germ's max HP (acid per tick, burst, zap).
func add_hazard(kind: int, a: Vector2, b: Vector2, r: float, warm: float, life: float, dmg: float, fx: float) -> void:
	if hz_kind.size() >= HZ_MAX:
		return
	hz_kind.append(kind)
	hz_a.append(a)
	hz_b.append(b)
	hz_r.append(r)
	hz_warm.append(warm)
	hz_warm0.append(maxf(warm, 0.01))
	hz_life.append(life)
	hz_life0.append(maxf(life, 0.01))
	hz_dmg.append(dmg)
	hz_fx.append(fx)
	_emit({"type": "hazard_warn", "kind": kind, "pos": a})


func _hz_count(kind: int) -> int:
	var n := 0
	for k in hz_kind:
		if k == kind:
			n += 1
	return n


func _hz_remove(k: int) -> void:
	var last := hz_kind.size() - 1  # packed arrays are values: each one by hand
	hz_kind[k] = hz_kind[last]
	hz_a[k] = hz_a[last]
	hz_b[k] = hz_b[last]
	hz_r[k] = hz_r[last]
	hz_warm[k] = hz_warm[last]
	hz_warm0[k] = hz_warm0[last]
	hz_life[k] = hz_life[last]
	hz_life0[k] = hz_life0[last]
	hz_dmg[k] = hz_dmg[last]
	hz_fx[k] = hz_fx[last]
	hz_kind.resize(last)
	hz_a.resize(last)
	hz_b.resize(last)
	hz_r.resize(last)
	hz_warm.resize(last)
	hz_warm0.resize(last)
	hz_life.resize(last)
	hz_life0.resize(last)
	hz_dmg.resize(last)
	hz_fx.resize(last)


## Share of a germ's max HP a hazard takes (elites and bosses take far less;
## our allies are never hit).
func _hz_germ_mult(i: int) -> float:
	if _tbeh[e_type[i]] == BEH_BOSS:
		return float(org.get("boss_mult", 0.02))
	return float(org.get("elite_mult", 0.2)) if e_elite[i] == 1 else 1.0


func _update_hazards(dt: float) -> void:
	p_slow_mult = 1.0
	if hz_kind.is_empty():
		return
	_hz_tick -= dt
	var tick := _hz_tick <= 0.0
	if tick:
		_hz_tick = float(org.get("tick_s", 0.5))
	var prev := _src
	_src = "hazard"
	var k := hz_kind.size() - 1
	while k >= 0:
		if k >= hz_kind.size():
			k -= 1
			continue
		if hz_warm[k] > 0.0:
			hz_warm[k] -= dt
			if hz_warm[k] <= 0.0 and (hz_kind[k] == HZ_BURST or hz_kind[k] == HZ_ZAP):
				_hz_fire(k)
				_hz_remove(k)
			k -= 1
			continue
		hz_life[k] -= dt
		if hz_life[k] <= 0.0:
			_hz_remove(k)
			k -= 1
			continue
		var a := hz_a[k]
		var r := hz_r[k]
		match hz_kind[k]:
			HZ_SLOW:
				if p_pos.distance_squared_to(a) < (r + p_radius * 0.5) ** 2:
					p_slow_mult = minf(p_slow_mult, hz_fx[k])
			HZ_ACID:
				if tick:
					if p_down <= 0.0 and p_dash_t <= 0.0 and p_iframes <= 0.0 and p_pos.distance_squared_to(a) < (r + p_radius * 0.3) ** 2:
						_hurt(hz_dmg[k], "acid", a)
					for i: int in query(a, r):
						if e_hp[i] > 0.0:
							_damage(i, e_maxhp[i] * hz_fx[k] * _hz_germ_mult(i), Vector2.ZERO, true, false)
		k -= 1
	_src = prev


## A burst or zap goes off: one hit to you if you are in it, a share of max
## HP to every germ in it (so luring them in pays), and a burst's ring of shots.
func _hz_fire(k: int) -> void:
	var a := hz_a[k]
	var b := hz_b[k]
	var r := hz_r[k]
	var kind := hz_kind[k]
	var hit_p := false
	if kind == HZ_BURST:
		hit_p = p_pos.distance_squared_to(a) < (r + p_radius * 0.4) ** 2
		for i: int in query(a, r):
			if e_hp[i] > 0.0:
				_damage(i, e_maxhp[i] * hz_fx[k] * _hz_germ_mult(i), (e_pos[i] - a).normalized() * 180.0)
		var sg: Dictionary = boss_def.get("sig", {})
		var n := int(sg.get("shots", 0))
		for s in n:
			_enemy_shot(a, Vector2.from_angle(TAU * s / n + _org_rng.randf() * 0.3), float(sg.get("shot_speed", 170.0)), float(sg.get("shot_dmg", 8.0)))
	else:
		var seg := b - a
		var len2 := maxf(seg.length_squared(), 1.0)
		var tp := clampf((p_pos - a).dot(seg) / len2, 0.0, 1.0)
		hit_p = p_pos.distance_to(a + seg * tp) < r + p_radius * 0.4
		var mid := (a + b) / 2.0
		for i: int in query(mid, sqrt(len2) / 2.0 + r):
			if e_hp[i] <= 0.0:
				continue
			var te := clampf((e_pos[i] - a).dot(seg) / len2, 0.0, 1.0)
			if e_pos[i].distance_to(a + seg * te) < r + e_rad[i]:
				_damage(i, e_maxhp[i] * hz_fx[k] * _hz_germ_mult(i), seg.normalized().orthogonal() * 120.0)
	if hit_p and p_down <= 0.0 and p_dash_t <= 0.0 and p_iframes <= 0.0:
		var burst := "puffer" if str(trait_cfg.get("id", "")) == "puffer" and boss_index < 0 else "spores"  # (the Spore Mother's own bursts only fall while she lives)
		_hurt(hz_dmg[k], burst if kind == HZ_BURST else "synapse", a)
	_emit({"type": "hazard_fire", "kind": kind, "a": a, "b": b, "radius": r})


## A stage boss's signature move (enemies.json boss + stages.json boss.sig;
## it replaces the Mother Cell's slam). rush: a telegraphed charge down a
## lane that leaves slowing clots; spores: telegraphed circles around you that
## burst; acid: lobs acid pools toward you; blink: vanishes and lands near
## you in a ring of shots, then synapse lines fan out from her.
func _boss_signature(i: int, sg: Dictionary, ph: int, pos: Vector2, dir: Vector2, dist: float, vel: Vector2, dt: float) -> Vector2:
	var every: Array = sg.get("every_s", [6.0, 5.0, 4.0])
	var id := str(sg.get("id", ""))
	match boss_sig:
		0:
			_boss_sig_cd -= dt
			if _boss_sig_cd > 0.0 or dist > float(sg.get("range", 700.0)):
				return vel
			boss_sig = 1
			boss_sig_t = float(sg.get("windup_s", 1.0))
			_sig_hp0 = p_hp  # a clean dodge (no damage until it resolves) earns the opening
			match id:
				"rush":
					boss_sig_dir = dir
					boss_sig_at = pos
				"blink":
					var side := Vector2.from_angle(_org_rng.randf() * TAU)
					boss_sig_at = p_pos + side * float(sg.get("dist", 300.0))
				"spores":
					var n := int((sg.get("count", [3, 4, 5]) as Array)[ph - 1])
					for k in n:
						var at := p_pos if k == 0 else p_pos + Vector2.from_angle(_org_rng.randf() * TAU) * _org_rng.randf_range(90.0, float(sg.get("spread", 260.0)))
						add_hazard(HZ_BURST, at, at, float(sg.get("radius", 85.0)), float(sg.get("warm_s", 1.3)) + 0.12 * k, 0.0, float(sg.get("dmg", 16.0)), float(sg.get("germ_frac", 0.5)))
				"acid":
					var n := int((sg.get("count", [3, 4, 5]) as Array)[ph - 1])
					var toward := (p_pos - pos).normalized()
					for k in n:
						var along := (k + 1.0) / n
						var at := pos.lerp(p_pos + toward * 60.0, along) + Vector2.from_angle(_org_rng.randf() * TAU) * _org_rng.randf_range(0.0, 50.0)
						add_hazard(HZ_ACID, at, at, float(sg.get("radius", 90.0)), float(sg.get("warm_s", 0.9)) + 0.15 * k, float(sg.get("life_s", 7.0)), float(sg.get("dmg", 8.0)), float(sg.get("germ_frac", 0.1)))
			_emit({"type": "boss_sig_windup", "id": id, "pos": pos, "at": boss_sig_at})
		1:
			boss_sig_t -= dt
			if id == "rush":
				boss_sig_dir = boss_sig_dir.slerp(dir, minf(1.0, dt * 1.5))  # tracks you a little while it winds up
				boss_sig_at = pos
			vel = Vector2.ZERO if id in ["rush", "blink"] else vel * 0.4
			if boss_sig_t <= 0.0:
				boss_sig = 2
				boss_sig_t = float(sg.get("s", 0.5)) if id == "rush" else _sig_resolve_s(sg, ph)
				_sig_drop = 0.0
				if id == "blink":
					_emit({"type": "boss_blink", "from": pos, "to": boss_sig_at})
					var n := int(sg.get("shots", 14))
					for k in n:
						_enemy_shot(boss_sig_at, Vector2.from_angle(TAU * k / n), float(boss_def.get("shot_speed", 210.0)), float(boss_def.get("shot_damage", 12.0)))
					var zaps := int((sg.get("zaps", [0, 2, 4]) as Array)[ph - 1])
					var a0 := _org_rng.randf() * TAU
					for k in zaps:
						var zd := Vector2.from_angle(a0 + TAU * k / maxf(zaps, 1.0))
						add_hazard(HZ_ZAP, boss_sig_at, boss_sig_at + zd * float(sg.get("zap_len", 900.0)), float(sg.get("zap_w", 30.0)), float(sg.get("zap_warm", 1.1)), 0.0, float(sg.get("dmg", 18.0)), 0.3)
					return (boss_sig_at - pos) / maxf(dt, 0.001)  # she lands there this step
		2:
			match id:
				"rush":
					boss_sig_t -= dt
					vel = boss_sig_dir * float(sg.get("speed", 900.0))
					_sig_drop -= dt
					if _sig_drop <= 0.0:
						_sig_drop = float(sg.get("clot_every_s", 0.08))
						add_hazard(HZ_SLOW, pos, pos, float(sg.get("clot_r", 60.0)), 0.0, float(sg.get("clot_life_s", 7.0)), 0.0, float(sg.get("slow", 0.5)))
					if boss_sig_t > 0.0:
						return vel
				_:
					boss_sig_t -= dt  # her spores / acid / zaps still landing: the opening waits for them (critic round 8)
					if boss_sig_t > 0.0:
						return vel
			var stg := float(sg.get("stagger_s", _boss_fight.get("stagger_s", 0.0)))
			if stg > 0.0 and p_hp < _sig_hp0 - p_max_hp * float(_boss_fight.get("stagger_hp_slack", 0.0)) - 0.01:  # her move caught you (a stray bump is forgiven): she shrugs it off, no opening
				_emit({"type": "boss_shrug", "pos": pos})
				stg = 0.0
			if stg > 0.0:  # round 8: a dodged signature move leaves her open (critic round 7: reward the dodge, give the fight a rhythm)
				boss_sig = 3
				boss_sig_t = stg
				_emit({"type": "boss_opening", "pos": pos, "s": stg})
				return Vector2.ZERO
			boss_sig = 0
			_boss_sig_cd = float(every[ph - 1])
		3:
			boss_sig_t -= dt
			if boss_sig_t <= 0.0:
				boss_sig = 0
				_boss_sig_cd = float(every[ph - 1])
			return Vector2.ZERO
	return vel


# ============================================================ Abilities

## Equips an ability for this run (Main / sim call it before the first step).
func equip_ability(id: String, lv: int) -> void:
	var cfg: Dictionary = data.get("lab", {})
	if id == "" or lv <= 0 or not cfg.get("abilities", {}).has(id):
		ability = ""
		return
	ability = id
	ability_lv = lv
	ab = Lab.ability_stats(cfg, id, lv)
	ab_kills = ability_cost() * clampf(float(stats.get("start_meters", 0.0)), 0.0, 0.99)  # Lab: Ready to Go


func ability_cost() -> float:
	return float(ab.get("kills", INF))


func ability_ready() -> bool:
	return ability != "" and ab_t <= 0.0 and ab_kills >= ability_cost() and state == "playing" and p_down <= 0.0 \
		and rift_state != RIFT_ACTIVE and rift_grace <= 0.0


func stasis_on() -> bool:
	return (ability == "stasis" and ab_t > 0.0) or dash_stop_t > 0.0


## A second you is fighting (Mitosis, or the daily's Two of You).
func clone_on() -> bool:
	return (ability == "mitosis" and ab_t > 0.0) or dm_power.has("clone")


## Damage of an ability hit: scaled like the dash (keeps up with enemy HP).
func _ability_power(base: float) -> float:
	return _dash_power(base)


## Tap: start the equipped ability (the meter refills with kills afterwards).
func use_ability() -> bool:
	if not ability_ready():
		return false
	ab_kills = 0.0
	ab_uses += 1
	ab_t = float(ab.duration_s)
	match ability:
		"stasis":
			stasis_kills = 0
		"engulf":
			_base_radius = p_radius
			p_radius = _base_radius * float(ab.get("scale", 3.0))
		"cloak":
			cloak_pos = p_pos
			ambush_t = 0.0
		"mitosis":
			clone_pos = p_pos
			_clone_cd = {}
			_clone_orbit = orbit_angle + PI
			_clone_echo = -1.0
			_build_clone_weapons()
	_emit({"type": "ability_used", "ability": ability, "pos": p_pos})
	return true


func _update_ability(dt: float) -> void:
	if ambush_t > 0.0:
		ambush_t -= dt
	if ab_t <= 0.0:
		return
	ab_t -= dt
	if p_down > 0.0:
		ab_t = 0.0  # Nucleus: knocked down, the ability ends
	match ability:
		"engulf":
			_engulf(dt)
		"mitosis":
			var side := p_facing.orthogonal() if p_facing != Vector2.ZERO else Vector2.UP
			var want := p_pos + side * float(ab.get("offset", 80.0))
			clone_pos = _in_dish(clone_pos.lerp(want, 1.0 - exp(-float(ab.get("follow", 6.0)) * dt)), p_radius)
	if ab_t <= 0.0:
		_end_ability()


func _end_ability() -> void:
	ab_t = 0.0
	match ability:
		"stasis":
			_stasis_shock()
		"engulf":
			p_radius = _base_radius
		"cloak":
			ambush_t = float(ab.get("ambush_after_s", 2.0))
			_ambushed = {}
		"mitosis":
			_clone_w = {}
	_emit({"type": "ability_end", "ability": ability, "pos": p_pos})


## While time is stopped: hit cooldowns and flashes still tick (so orbits
## keep hitting), nothing moves.
func _tick_frozen(dt: float) -> void:
	p_pull = Vector2.ZERO
	for i in e_pos.size():
		if e_flash[i] > 0.0:
			e_flash[i] -= dt
		if e_hitcd[i] > 0.0:
			e_hitcd[i] -= dt


## Time restarts: built-up knockback is dropped and a shockwave hits
## everything nearby, stronger for every kill made during the stop.
func _stasis_shock() -> void:
	for i in e_knock.size():
		e_knock[i] = Vector2.ZERO
	var r := float(ab.get("shock_radius", 340.0))
	var mult := minf(1.0 + float(ab.get("shock_per_kill", 0.12)) * stasis_kills, float(ab.get("shock_max_mult", 4.0)))
	var dmg := _ability_power(float(ab.get("shock_damage", 30.0))) * mult
	var prev := _src
	_src = "ability"
	_rebuild_grid()
	for i: int in query(p_pos, r):
		_damage(i, dmg, (e_pos[i] - p_pos).normalized() * 360.0)
	_src = prev
	_emit({"type": "stasis_shock", "pos": p_pos, "radius": r, "kills": stasis_kills})
	_emit({"type": "nova", "pos": p_pos, "radius": r})
	_process_dead()


## Engulf: germs you touch are swallowed whole (a little heal each); elites
## and bosses take a bite every bite_interval_s instead.
func _engulf(_dt: float) -> void:
	var prev := _src
	_src = "ability"
	var heal := p_max_hp * float(ab.get("heal_frac", 0.01))
	for i: int in query(p_pos, p_radius):
		if e_hp[i] <= 0.0:
			continue
		if e_elite[i] == 1 or _tbeh[e_type[i]] == BEH_BOSS or e_uid[i] == rift_uid:
			if e_hitcd[i] <= 0.0:
				e_hitcd[i] = float(ab.get("bite_interval_s", 0.4))
				_damage(i, _ability_power(float(ab.get("bite_damage", 40.0))), (e_pos[i] - p_pos).normalized() * 200.0)
		else:
			_damage(i, 1.0e6, Vector2.ZERO, false)
			p_hp = minf(p_max_hp, p_hp + heal)
			_emit({"type": "engulfed", "pos": e_pos[i]})
	_src = prev


## Mitosis: the clone's weapons are yours at `power` damage.
func _build_clone_weapons() -> void:
	_clone_w = {}
	var pw := float(dm_power.get("clone", ab.get("power", 0.5)))
	for id in wstats:
		var w: Dictionary = wstats[id].duplicate()
		if w.has("damage"):
			w.damage = float(w.damage) * pw
		_clone_w[id] = w
		if not _clone_cd.has(id):
			_clone_cd[id] = 0.3


## Runs the weapon code a second time from the clone (own cooldowns, orbit
## angle and nova echo), then puts the player's state back.
func _clone_weapons(dt: float) -> void:
	var keep_pos := p_pos
	var keep_cd := cooldowns
	var keep_w := wstats
	var keep_ang := orbit_angle
	var keep_echo := _nova_echo
	var keep_lash := [_lash_echo, _lash_dir]
	_lash_echo = _clone_lash_echo
	var keep_orbs := orbit_points.duplicate()
	p_pos = clone_pos
	_cloning = true
	cooldowns = _clone_cd
	wstats = _clone_w
	orbit_angle = _clone_orbit
	_nova_echo = _clone_echo
	_update_weapons(dt)
	_cloning = false
	_clone_orbit = orbit_angle
	_clone_echo = _nova_echo
	_clone_lash_echo = _lash_echo
	_lash_echo = keep_lash[0]
	_lash_dir = keep_lash[1]
	keep_orbs.append_array(orbit_points)
	p_pos = keep_pos
	cooldowns = keep_cd
	wstats = keep_w
	orbit_angle = keep_ang
	_nova_echo = keep_echo
	orbit_points = keep_orbs


# ========================================================= Today's Strain
# The daily match (balance.daily, GameData.apply_daily): a fixed wave script of
# set pieces, a random stage boss every few minutes, one power no other run has,
# and germs that get faster until you fall. Nothing here runs in other modes.

var dm: Dictionary = {}  # balance.daily ({} = any other run)
var dm_power: Dictionary = {}
var dm_boss_t := 0.0  # when the next boss is due
var bosses_down := 0
var dash_stop_t := 0.0  # Time Stopper: the germs stand still this long
var pieces: Array = []  # set pieces under way: {def, t (< 0 while it warns), a, b, c, at, sent}
var _march := {}  # uid -> how a germ in formation moves until it breaks off
var _march_end := 0.0
var _guarded := {}  # uid of a guarded elite -> its position this step
var _tl_i := 0
var _dm_boss_n := 0
var _dm_speed0 := 1.0
# What comes and what you're offered each have their own dice in the daily, so
# how you play can't change them. Everywhere else they are the run's own.
var _wave_rng: RandomNumberGenerator = rng
var _offer_rng: RandomNumberGenerator = rng


func _setup_daily() -> void:
	dm_power = dm.get("power", {})
	dm_boss_t = float(dm.boss_every_s)
	_dm_speed0 = _v_speed
	_wave_rng = RandomNumberGenerator.new()
	_wave_rng.seed = int(dm.seed) * 31 + 5
	_offer_rng = RandomNumberGenerator.new()
	_offer_rng.seed = int(dm.seed) * 17 + 3


## The day's weapon starts evolved, a second one at a middle level.
func _daily_kit() -> void:
	var first := str(bal.start_weapon)
	var second := str(dm.second)
	owned[first] = Upgrades.max_level(upgrade_defs[first])
	owned[second] = mini(int(dm.second_level), Upgrades.max_level(upgrade_defs[second]))
	var ready := [first]
	if bool(dm_power.get("both_evolved", false)):
		owned[second] = Upgrades.max_level(upgrade_defs[second])
		ready.append(second)
	for id: String in ready:
		if evolution_defs.has(id):
			evolved[id] = evolution_defs[id].id
			_evo_announced[id] = true


## The daily's germs toughen by a factor every minute (1.0 in any other run):
## the shared cell outgrows anything that only adds up.
func _daily_growth(key: String) -> float:
	return pow(float(dm.growth[key]), time / 60.0) if dm.has("growth") else 1.0


func _update_daily_power(dt: float) -> void:
	if dash_stop_t > 0.0:
		dash_stop_t = maxf(0.0, dash_stop_t - dt)
		if dash_stop_t <= 0.0:
			for i in e_knock.size():
				e_knock[i] = Vector2.ZERO  # shoves built up while they stood still don't fling them
	if dm_power.has("clone"):
		var side := p_facing.orthogonal() if p_facing != Vector2.ZERO else Vector2.UP
		if clone_pos == Vector2.ZERO:
			clone_pos = p_pos + side * 80.0
		clone_pos = _in_dish(clone_pos.lerp(p_pos + side * 85.0, 1.0 - exp(-6.0 * dt)), p_radius)


func _update_daily(dt: float) -> void:
	var sp: Dictionary = dm.speed
	_v_speed = _dm_speed0 * (1.0 + minf(float(sp.max), maxf(0.0, time - float(sp.from_s)) / 60.0 * float(sp.per_min)))
	if time >= dm_boss_t and boss_arrive_t <= 0.0:
		if boss_index >= 0:
			dm_boss_t = time + 5.0  # the last one still lives: the next waits for her
		else:
			dm_boss_t = maxf(dm_boss_t, floorf(time / float(dm.boss_every_s)) * float(dm.boss_every_s)) + float(dm.boss_every_s)
			_daily_boss()
	var tl: Array = dm.timeline
	while _tl_i < tl.size() and time >= float(tl[_tl_i].t):
		var e: Dictionary = tl[_tl_i]
		_tl_i += 1
		var def: Dictionary = dm.pieces[int(e.piece)]
		pieces.append({"def": def, "t": -float(def.warn_s), "a": float(e.a), "b": float(e.b), "c": float(e.c), "at": p_pos, "sent": 0})
		_emit({"type": "set_piece", "id": str(def.id), "name": str(def.name), "tip": str(def.tip)})
	for k in range(pieces.size() - 1, -1, -1):
		pieces[k].t = float(pieces[k].t) + dt
		if float(pieces[k].t) >= 0.0 and _run_piece(pieces[k]):
			pieces.remove_at(k)
	if not _march.is_empty():
		if time > _march_end:
			_march.clear()
		_guarded.clear()
		for i in e_elite.size():
			if e_elite[i] == 1 and e_hp[i] > 0.0:
				_guarded[e_uid[i]] = e_pos[i]


## The next stage boss takes the boss's place in this run's own data.
func _daily_boss() -> void:
	var bs: Dictionary = dm.bosses[_dm_boss_n % dm.bosses.size()]
	_dm_boss_n += 1
	for k in ["name", "color", "sprite", "sig", "intro"]:
		boss_def.erase(k)
		if bs.has(k):
			boss_def[k] = bs[k]
	if not boss_def.has("name"):
		boss_def["name"] = "MOTHER CELL"
	_boss_slam_cd = float(boss_def.get("slam_every_s", 6.5))
	_boss_sig_cd = float(bs.get("sig", {}).get("first_s", 5.0))
	boss_spawn_t = -1.0
	boss_kill_t = -1.0
	boss_landed_t = -1.0
	_land_wave_done = false
	boss_arrive_t = float(_entrance.get("warn_s", 1.2))
	var la := Vector2.from_angle(_wave_rng.randf() * TAU)
	boss_arrive_at = _valid_spawn(p_pos + Vector2(la.x, la.y * float(_entrance.get("y_squash", 0.6))) * float(_entrance.get("dist", 340.0)))
	_emit({"type": "boss_incoming", "pos": boss_arrive_at})


func _piece_count(n: float) -> int:
	var sc: Dictionary = dm.script
	var grown := roundi(n * minf(float(sc.grow_max), 1.0 + float(sc.grow_per_min) * time / 60.0))
	return mini(grown, maxi(int(sc.max_alive) - hostile_count(), roundi(n * 0.5)))


## One germ of a set piece: `move` = how it marches (none = it hunts at once).
func _piece_germ(def: Dictionary, id: String, at: Vector2, move: Dictionary = {}) -> void:
	_add_enemy(id, at)
	var i := e_pos.size() - 1
	var m := float(def.get("hp_mult", 1.0))
	e_hp[i] *= m
	e_maxhp[i] *= m
	if not move.is_empty():
		_march[e_uid[i]] = move
		_march_end = maxf(_march_end, float(move.get("until", time + 60.0)))


## Sends a set piece's germs; true once all of them are out.
func _run_piece(pc: Dictionary) -> bool:
	var def: Dictionary = pc.def
	var a := float(pc.a)
	var dir := Vector2.from_angle(a)
	var id := str(def.enemy)
	match str(def.id):
		"rings":
			for ring: Array in def.rings:
				var n := _piece_count(float(ring[1]))
				var gap := int(def.gap)
				for k in n - gap:  # the gap sits at angle a, the next ring's opposite
					var at: Vector2 = p_pos + Vector2.from_angle(a + TAU * (k + gap * 0.5 + 0.5) / n) * float(ring[0])
					_piece_germ(def, id, at, {"to": p_pos, "speed": float(def.speed), "until": time + float(ring[0]) / float(def.speed)})
				a += PI
			return true
		"wall":
			var n := _piece_count(float(def.count))
			var hole := roundi(lerpf(n * 0.28, n * 0.72 - float(def.gap), float(pc.b)))
			var row := dir.orthogonal()
			for k in n:
				if k >= hole and k < hole + int(def.gap):
					continue
				var at := p_pos - dir * float(def.dist) + row * (k - (n - 1) * 0.5) * float(def.space)
				_piece_germ(def, id, at, {"v": dir * float(def.speed), "until": time + 1.7 * float(def.dist) / float(def.speed)})
			return true
		"stampede":
			var n := _piece_count(float(def.count)) if int(pc.sent) == 0 else int(pc.n)
			pc["n"] = n
			var side := dir.orthogonal()
			var due := mini(n, ceili(n * minf(1.0, float(pc.t) / float(def.over_s) + 0.05)))
			while int(pc.sent) < due:
				pc.sent = int(pc.sent) + 1
				var off := fposmod(float(pc.b) + int(pc.sent) * 0.618, 1.0) - 0.5
				_piece_germ(def, id, pc.at - dir * float(def.dist) + side * off * float(def.width), {"v": dir * float(def.speed), "until": time + 1.8 * float(def.dist) / float(def.speed)})
			return int(pc.sent) >= n
		"spiral":
			var n := _piece_count(float(def.count)) if int(pc.sent) == 0 else int(pc.n)
			pc["n"] = n
			var due := mini(n, ceili(n * minf(1.0, float(pc.t) / float(def.over_s) + 0.02)))
			var turn := 1.0 if float(pc.b) < 0.5 else -1.0
			while int(pc.sent) < due:
				var q := float(pc.sent) / n
				pc.sent = int(pc.sent) + 1
				for arm in 2:
					if arm == 1 and int(pc.sent) % 2 == 0:
						continue  # a second, thinner arm across from it
					_piece_germ(def, id, _valid_spawn(p_pos + Vector2.from_angle(a + PI * arm + turn * TAU * float(def.turns) * q) * float(def.dist)))
			return int(pc.sent) >= n
		"guard":
			var at := _spawn_point()
			_add_enemy(str(def.elite), at, true)
			var boss_uid := e_uid[e_uid.size() - 1]
			_emit({"type": "elite_spawn", "id": str(def.elite), "affix": affix_id(e_pos.size() - 1), "affix2": affix2_id(e_pos.size() - 1)})
			var n := _piece_count(float(def.count))
			for k in n:
				var ang := TAU * k / n
				_piece_germ(def, id, at + Vector2.from_angle(ang) * float(def.radius), {"of": boss_uid, "a": ang, "r": float(def.radius), "spin": float(def.spin), "until": time + 45.0})
			return true
		"eggs":
			var n := _piece_count(float(def.count))
			for k in n:
				var far := lerpf(float(def.radius[0]), float(def.radius[1]), fposmod(float(pc.b) + k * 0.618, 1.0))
				var at := _valid_spawn(p_pos + Vector2.from_angle(a + TAU * k / n) * far)
				_piece_germ(def, id, at)
				_emit({"type": "sac_in", "pos": at})
			return true
		"heist":  # a gang of Hoarders, already loaded; only the first has the chest
			for k in int(def.count):
				var at := _valid_spawn(p_pos + Vector2.from_angle(a + TAU * k / int(def.count)) * float(def.radius))
				_piece_germ(def, id, at)
				e_adir[e_adir.size() - 1] = Vector2(float(def.loaded), 0.0 if k == 0 else 1.0)
				_emit({"type": "sac_in", "pos": at})
			return true
	return true


## How a germ in formation moves this step; it breaks off (and hunts like any
## other) once its time is up or what it guards is gone.
func _march_velocity(i: int, pos: Vector2) -> Vector2:
	var m: Dictionary = _march[e_uid[i]]
	if time > float(m.until) or (m.has("of") and not _guarded.has(m.of)):
		_march.erase(e_uid[i])
		return Vector2.ZERO
	if m.has("of"):
		var want: Vector2 = _guarded[m.of] + Vector2.from_angle(float(m.a) + time * float(m.spin)) * float(m.r)
		return ((want - pos) * 5.0).limit_length(330.0)
	if m.has("to"):
		return (m.to - pos).normalized() * float(m.speed)
	return m.v


# ================================================================ the Army

## Cells of finished runs that fight beside you (Army.squad: [{cell, weapon}]).
## Call before the first step. Each brings one weapon at the levels it had at
## this moment of its own run, with your bonuses, at `power` damage. It can't be
## hurt; a cell whose run ended in death bursts at that same second.
func set_army(squad: Array, cfg: Dictionary) -> void:
	army = []
	army_cfg = cfg
	for s in squad:
		if not upgrade_defs.has(s.weapon):
			continue  # a weapon this build doesn't have
		army.append({"weapon": str(s.weapon), "row": s.cell.weapons[s.weapon], "end": float(s.cell.end), "won": bool(s.cell.won),
			"shape": str(s.cell.get("shape", "")), "skin": s.cell.get("skin", {}),
			"offs": Army.offsets(s.cell, float(cfg.get("drift_s", 0.8)), float(cfg.get("reach", 170.0))),
			"alive": true, "pos": p_pos, "vel": Vector2.ZERO, "lv": 0, "evo": false, "w": {}, "face": Vector2.RIGHT,
			"cooldowns": {s.weapon: 0.5}, "evolved": {}, "orbit_angle": 0.0, "orbit_points": PackedVector2Array(), "orbit_size": 0.0,
			"_nova_echo": -1.0, "_lash_echo": -1.0, "_lash_dir": Vector2.RIGHT, "ray_charge": -1.0, "ray_dir": Vector2.RIGHT,
			"tc_pos": PackedVector2Array(), "tc_state": PackedInt32Array(), "tc_t": PackedFloat32Array(), "tc_tgt": PackedVector2Array(), "tc_hit": [],
			"mine_pos": PackedVector2Array(), "mine_t": PackedFloat32Array()})
	_army_dirty = true


## Weapon state each cell keeps to itself while it runs the player's code.
const ARMY_STATE := ["cooldowns", "evolved", "orbit_angle", "orbit_points", "orbit_size", "_nova_echo", "_lash_echo", "_lash_dir",
	"ray_charge", "ray_dir", "tc_pos", "tc_state", "tc_t", "tc_tgt", "tc_hit", "mine_pos", "mine_t"]


func _army_swap(g: Dictionary) -> void:
	for k in ARMY_STATE:
		var mine: Variant = get(k)
		set(k, g[k])
		g[k] = mine


func _update_army(dt: float) -> void:
	var dirty := _army_dirty
	_army_dirty = false
	var keep_w := wstats
	var keep_pos := p_pos
	var keep_src := _src
	var n := army.size()
	for k in n:
		var g: Dictionary = army[k]
		if not g.alive:
			continue
		if not g.won and time >= g.end:
			_army_fall(g)
			continue
		# Its old moves, from a spot beside you. A winner's run starts over when it ends.
		var old_t := fmod(time, g.end)
		var spot := Vector2.from_angle(PI * 0.75 + TAU * k / n) * float(army_cfg.get("gap", 95.0))
		var at: Vector2 = g.pos.lerp(p_pos + spot + Army.offset_at(g.offs, old_t), 1.0 - exp(-float(army_cfg.get("follow", 6.0)) * dt))
		var off := at - p_pos
		var min_gap := float(army_cfg.get("min_gap", 80.0))
		if off.length() < min_gap:  # never under you: both have to be seen
			at = p_pos + (off.normalized() if off.length() > 1.0 else spot.normalized()) * min_gap
		g.vel = (at - g.pos) / maxf(dt, 0.0001)
		g.pos = at
		if g.vel.length_squared() > 400.0:
			g.face = g.vel.normalized()
		# The levels it had by now.
		var lv := maxi(Army.level_at(g.row, time), 1)
		var evo: bool = float(g.row.evo) >= 0.0 and time >= float(g.row.evo) and evolution_defs.has(g.weapon)
		if dirty or lv != g.lv or evo != g.evo:
			g.lv = lv
			g.evo = evo
			g.evolved = {g.weapon: evolution_defs[g.weapon].id} if evo else {}
			g.w = _weapon_stats(g.weapon, lv, evo)
			g.w.damage *= float(army_cfg.get("power", 0.5))
			g.w.erase("heal_on_hit")
		_army_swap(g)
		_army_on = true
		wstats = {g.weapon: g.w}
		p_pos = at
		_update_weapons(dt)
		p_pos = keep_pos
		wstats = keep_w
		_army_on = false
		_army_swap(g)
	_src = keep_src


## The second its own run ended: it bursts, shoving and hurting what's near.
func _army_fall(g: Dictionary) -> void:
	g.alive = false
	g.orbit_points = PackedVector2Array()
	g.mine_pos = PackedVector2Array()
	g.tc_pos = PackedVector2Array()
	var r := float(army_cfg.get("fall_radius", 190.0))
	var keep := _src
	_src = "army"
	for i: int in query(g.pos, r):
		_damage(i, float(g.w.get("damage", 0.0)) * float(army_cfg.get("fall_mult", 4.0)), (e_pos[i] - g.pos).normalized() * float(army_cfg.get("fall_knock", 420.0)))
	_src = keep
	_emit({"type": "army_fall", "pos": g.pos, "radius": r})


# ============================================================ Nucleus mode

func _setup_defense() -> void:
	def_on = true
	dcfg = bal.defense
	dish_r = float(dcfg.dish_radius)
	core_r = float(dcfg.core_radius)
	core_max = float(dcfg.core_hp)
	core_hp = core_max
	biomass = float(dcfg.start_biomass)
	tower_defs = data.get("towers", [])
	wave_count = data.waves.defense.waves.size()
	var n := int(dcfg.pads)
	for k in n:
		var a := -PI / 2.0 + TAU * k / n
		pad_pos.append(Vector2(cos(a), sin(a)) * float(dcfg.pad_radius))
		pad_tower.append(-1)
		pad_level.append(0)
		pad_cd.append(0.0)
		pad_progress.append(0.0)
	var nv := int(dcfg.vents)
	for k in nv:
		var a := -PI / 2.0 + PI / nv + TAU * k / nv  # between the pads' axes
		vent_pos.append(Vector2(cos(a), sin(a)) * (dish_r - 70.0))
	p_pos = core_pos + Vector2(0, core_r + 60.0)
	wave_state = "breather"
	wave_t = float(dcfg.first_breather_s)
	_set_vents(0)


func _set_vents(wave_index: int) -> void:
	vents_active.clear()
	for v in wave_def(wave_index).vents:
		vents_active.append(int(v))


## Wave definition by 0-based index: the table, then generated Free Mode
## waves (the last table wave grown each wave, every vent, more elites, a
## boss every few waves).
func wave_def(index: int) -> Dictionary:
	var table: Array = data.waves.defense.waves
	if index < table.size():
		return table[index]
	var last: Dictionary = table[-1]
	var n := index - table.size() + 1  # 1 = first Free Mode wave
	var vents := []
	for k in vent_pos.size():
		vents.append(k)
	return {
		"duration": last.duration, "enemies": last.enemies, "vents": vents,
		"budget": float(last.budget) * pow(float(dcfg.free_budget_growth), n),
		"elites": int(dcfg.free_elites) + n / 2,
		"boss": (index + 1) % int(dcfg.free_boss_every) == 0,
	}


## True during the breather before a boss wave (for the HUD's warning).
func next_wave_is_boss() -> bool:
	return wave_state == "breather" and bool(wave_def(wave).get("boss", false))


func _vent_point() -> Vector2:
	var v := vent_pos[vents_active[rng.randi() % vents_active.size()]] if not vents_active.is_empty() else vent_pos[0]
	return v + Vector2(rng.randf_range(-50, 50), rng.randf_range(-50, 50))


## Enemy HP and damage growth: over time normally, per wave in Nucleus mode
## (so stalling a wave doesn't make the next one tankier).
func _hp_mult() -> float:
	return _base_hp_mult() * float(bal.get("difficulty", {}).get("enemy_hp_mult", 1.0))


func _dmg_mult() -> float:
	return _base_dmg_mult()


## Per-mode difficulty (balance.difficulty, set in modes.json): enemy HP
## multiplies the growth below; damage_taken_mult only scales damage to the
## player (in _hurt), so Swarm allies aren't affected.
func _base_hp_mult() -> float:
	if def_on:
		return (1.0 + float(dcfg.hp_growth_per_wave) * maxi(wave - 1, 0)) * pow(float(dcfg.free_hp_compound), _free_waves())
	return director.hp_mult(time) * _daily_growth("hp_per_min")


func _base_dmg_mult() -> float:
	if def_on:
		return (1.0 + float(dcfg.damage_growth_per_wave) * maxi(wave - 1, 0)) * pow(float(dcfg.free_damage_compound), _free_waves())
	return director.damage_mult(time) * _daily_growth("dmg_per_min")


## Free Mode waves played so far (compounding difficulty), 0 before.
func _free_waves() -> int:
	return maxi(wave - wave_count, 0) if free_mode else 0


func _in_dish(p: Vector2, r: float) -> Vector2:
	if rift_state == RIFT_ACTIVE:
		var ar := float(bal.rift.arena_radius)
		var o := p - RIFT_CENTER
		return RIFT_CENTER + o.normalized() * (ar - r) if o.length_squared() > (ar - r) * (ar - r) else p
	if terr != null:
		return terr.clamp_inside(p, r)
	if dish_r > 0.0 and p.length_squared() > (dish_r - r) * (dish_r - r):
		return p.normalized() * (dish_r - r)
	return p


func _update_down(dt: float) -> void:
	p_down -= dt
	if p_down > 0.0:
		return
	p_down = 0.0
	p_vel = Vector2.ZERO
	p_pos = core_pos + Vector2(0, core_r + 40.0)
	p_hp = p_max_hp
	p_iframes = float(dcfg.respawn_iframes_s)
	_emit({"type": "respawn", "pos": p_pos})


## Wave flow: breather (countdown) -> spawning (budget released at the vents)
## -> fighting (until nearly clear, or a max wait so turtling can't stall).
func _update_waves(dt: float) -> void:
	match wave_state:
		"breather":
			core_hp = minf(core_max, core_hp + float(dcfg.core_regen_breather) * dt)
			wave_t -= dt
			if wave_t <= 0.0:
				_start_wave()
		"spawning":
			for order in director.update_wave(dt, hostile_count()):
				var c := _vent_point()
				for k in int(order.count):
					_add_enemy(order.id, c + Vector2(rng.randf_range(-40, 40), rng.randf_range(-40, 40)))
			if director.wave_spawned():
				wave_state = "fighting"
				wave_t = 0.0
		"fighting":
			wave_t += dt
			var last := wave >= wave_count and not free_mode
			var left := hostile_count()
			if left == 0 or (not last and (left <= int(dcfg.clear_left) or wave_t >= float(dcfg.max_wave_wait_s))):
				_wave_cleared()


func _start_wave() -> void:
	var def := wave_def(wave)
	wave += 1
	wave_state = "spawning"
	director.start_wave(def)
	var el: Dictionary = data.waves.elites
	var choices := []
	for e in def.enemies:
		if el.types.has(e):
			choices.append(e)
	for k in int(def.get("elites", 0)):
		if choices.is_empty():
			break
		var id: String = choices[rng.randi() % choices.size()]
		_add_enemy(id, _vent_point(), true)
		_emit({"type": "elite_spawn", "id": id, "affix": affix_id(e_pos.size() - 1), "affix2": affix2_id(e_pos.size() - 1)})
	if def.get("boss", false):
		_add_enemy("boss", _vent_point())
		_emit({"type": "boss_spawn", "pos": e_pos[e_pos.size() - 1]})
	_emit({"type": "wave_start", "wave": wave, "of": wave_count, "boss": def.get("boss", false)})


func _wave_cleared() -> void:
	waves_cleared += 1
	var bonus := float(dcfg.wave_bonus) + float(dcfg.wave_bonus_per_wave) * (wave - 1)
	biomass += bonus
	_emit({"type": "wave_clear", "wave": wave, "bonus": roundi(bonus)})
	wave_state = "breather"
	_set_vents(wave)
	wave_t = float(dcfg.boss_breather_s) if next_wave_is_boss() else float(dcfg.breather_s)
	if wave == wave_count and not free_mode:
		state = "defense_won"  # Main offers COLLECT or KEEP GOING
		_emit({"type": "victory"})


## Win screen: take the reward (ends the run as a win).
func collect_win() -> void:
	if state == "defense_won":
		state = "won"


## Win screen: keep going into endless Free Mode waves.
func start_free_mode() -> void:
	if state == "defense_won":
		free_mode = true
		state = "playing"
		_emit({"type": "free_mode"})


## Germs touching the nucleus damage it on a short tick.
func _update_core(dt: float) -> void:
	_core_tick += dt
	var tick := float(dcfg.core_tick_s)
	if _core_tick < tick:
		return
	_core_tick -= tick
	var dmg := 0.0
	for i: int in query(core_pos, core_r + 6.0):
		if e_hp[i] <= 0.0:
			continue
		var d: Dictionary = enemy_defs[e_type[i]]
		dmg += float(d.damage) * (float(data.waves.elites.damage_mult) if e_elite[i] == 1 else 1.0)
	if dmg > 0.0:
		_hurt_core(dmg * float(dcfg.core_damage_mult) * _dmg_mult() * tick / 0.5)


func _hurt_core(amount: float) -> void:
	if state != "playing" or cheat_god or bal.get("debug", {}).get("invincible", false):
		return
	core_hp -= amount
	_emit({"type": "core_hit", "amount": amount})
	if core_hp <= 0.0:
		core_hp = 0.0
		state = "dead"
		death_cause = "nucleus"
		_emit({"type": "death"})


## Cost of the next build/upgrade on a pad, or -1 if its tower is maxed.
## Empty pads build the first tower type (step 1: Bolt Spire only).
func pad_next_cost(k: int) -> int:
	if pad_tower[k] < 0:
		var cheapest := -1
		for t in tower_defs:
			var c := int(t.levels[0].cost)
			if cheapest < 0 or c < cheapest:
				cheapest = c
		return cheapest
	var t: Dictionary = tower_defs[pad_tower[k]]
	if pad_level[k] >= t.levels.size():
		return -1
	return int(t.levels[pad_level[k]].cost)


func tower_cost(type: int) -> int:
	return int(tower_defs[type].levels[0].cost)


## The pad the player stands on, or -1.
func pad_under_player() -> int:
	if p_down > 0.0:
		return -1
	var r := float(dcfg.pad_size)
	for k in pad_pos.size():
		if p_pos.distance_squared_to(pad_pos[k]) < r * r:
			return k
	return -1


## Standing on a pad fills its ring; when full it builds or upgrades, if the
## biomass covers it. Step off and back on for the next level.
func _update_pads(dt: float) -> void:
	var on := pad_under_player()
	if on != _pad_latch:
		_pad_latch = -1
	for k in pad_pos.size():
		if k != on or k == _pad_latch:
			pad_progress[k] = maxf(0.0, pad_progress[k] - dt * 2.0)
	if on < 0 or on == _pad_latch:
		return
	var cost := pad_next_cost(on)
	if pad_tower[on] < 0 or cost < 0 or biomass < float(cost):
		# Empty pads are built from the HUD's tower bar (build_tower), not the ring.
		pad_progress[on] = maxf(0.0, pad_progress[on] - dt * 2.0)
		return
	pad_progress[on] += dt / float(dcfg.build_s)
	if pad_progress[on] >= 1.0:
		pad_progress[on] = 0.0
		_pad_latch = on
		_build(on, cost)


## The empty pad the player stands on (the HUD shows the tower bar), or -1.
func empty_pad_under_player() -> int:
	var k := pad_under_player()
	return k if k >= 0 and pad_tower[k] < 0 else -1


## Tower bar tap: build tower `type` on the empty pad under the player. The
## game keeps running (no pause). Returns false if it can't.
func build_tower(type: int) -> bool:
	var k := empty_pad_under_player()
	if state != "playing" or k < 0 or type < 0 or type >= tower_defs.size() or biomass < float(tower_cost(type)):
		return false
	pad_tower[k] = type
	pad_level[k] = 0
	_build(k, tower_cost(type), true)
	_pad_latch = k  # no instant upgrade: step off and back on for the ring
	return true


func _build(k: int, cost: int, fresh: bool = false) -> void:
	biomass -= float(cost)
	fresh = fresh or pad_tower[k] < 0
	if pad_tower[k] < 0:
		pad_tower[k] = 0
	if fresh:
		towers_built += 1
	pad_level[k] += 1
	pad_cd[k] = 0.3
	var t: Dictionary = tower_defs[pad_tower[k]]
	_emit({"type": "tower_built" if fresh else "tower_upgraded", "pad": k, "pos": pad_pos[k], "name": t.name, "level": pad_level[k], "color": t.get("color", "#ffffff")})


## A tower's stats at its level, with the player's might and haste applied.
func tower_stats(k: int) -> Dictionary:
	var w: Dictionary = tower_defs[pad_tower[k]].levels[pad_level[k] - 1].duplicate()
	# Towers grow with the waves (enemy HP does too), plus the player's might.
	w.damage = float(w.damage) * (1.0 + float(stats.might)) * (1.0 + float(dcfg.tower_growth_per_wave) * maxi(wave - 1, 0))
	w.cooldown = maxf(0.1, float(w.cooldown) * haste_mult(float(stats.haste)))
	return w


func _update_towers(dt: float) -> void:
	_tower_spin += dt
	tower_orbs.clear()
	tower_orb_r.clear()
	tower_orb_type.clear()
	for k in pad_pos.size():
		if pad_tower[k] < 0:
			continue
		var weapon: String = tower_defs[pad_tower[k]].weapon
		if weapon == "orbit":
			_tower_orbit(k)
			continue
		pad_cd[k] -= dt
		if pad_cd[k] > 0.0:
			continue
		var w := tower_stats(k)
		if weapon == "nova":
			if query(pad_pos[k], float(w.area)).is_empty():
				pad_cd[k] = 0.0
				continue
			pad_cd[k] = float(w.cooldown)
			_fire_nova(w, pad_pos[k])
			continue
		var tgt := _priority_target(pad_pos[k], float(w.range))
		if weapon == "chain":
			if tgt < 0:
				pad_cd[k] = 0.0
				continue
			pad_cd[k] = float(w.cooldown)
			_fire_chain(pad_pos[k], tgt, w, false)
			continue
		if tgt < 0:
			pad_cd[k] = 0.0
			continue
		pad_cd[k] = float(w.cooldown)
		var base := (e_pos[tgt] - pad_pos[k]).normalized()
		var n := int(w.get("count", 1))
		for j in n:
			var ang := deg_to_rad(9.0) * (j - (n - 1) / 2.0)
			var had := b_pos.size()
			_spawn_bullet(base.rotated(ang) * float(w.speed), w, pad_pos[k])
			if b_pos.size() > had:
				b_ally[-1] = 2  # BULLET_SRC "towers": not your Pulse Bolt's damage, buffs or resistance (B-030)
		_emit({"type": "shoot", "tower": k})


## Antibody Post: orbs circle the pad, hit what they touch and eat shots.
func _tower_orbit(k: int) -> void:
	var w := tower_stats(k)
	var n := int(w.count)
	for j in n:
		var a := _tower_spin * float(w.spin) + TAU * j / n + k
		var c: Vector2 = pad_pos[k] + Vector2(cos(a), sin(a)) * float(w.orbit_radius)
		tower_orbs.append(c)
		tower_orb_r.append(float(w.size))
		tower_orb_type.append(pad_tower[k])
		_block_shots(c, float(w.size))
		for i: int in query(c, float(w.size)):
			if e_hitcd[i] <= 0.0 and e_hp[i] > 0.0:
				e_hitcd[i] = float(w.hit_interval)
				_damage(i, float(w.damage), (e_pos[i] - pad_pos[k]).normalized() * float(w.knockback))


# ================================================================ Volatile

## Germs killed by the dash burst, hurting neighbours by a share of their own
## max HP; burst kills can chain up to player.volatile_chain generations.
func _volatile_bursts(bursts: Array) -> void:
	var pl: Dictionary = bal.player
	var lv := float(stats.get("dash_volatile", 0.0))
	var frac := float(pl.volatile_frac) + float(pl.volatile_frac_per_level) * lv
	var radius := float(pl.volatile_radius) + float(pl.volatile_radius_per_level) * lv
	var max_gen := int(pl.volatile_chain)
	var prev := _src
	_src = "dash"
	for b in bursts:
		var pos: Vector2 = b[0]
		var dmg := float(b[1]) * frac / _vhp()  # not scaled by Virulence (like the dash)
		var gen: int = b[2]
		_emit({"type": "volatile", "pos": pos, "radius": radius})
		for i: int in query(pos, radius):
			if e_hp[i] <= 0.0:
				continue
			_damage(i, dmg, (e_pos[i] - pos).normalized() * 160.0, false)
			if e_hp[i] <= 0.0 and gen < max_gen:
				_volatile[e_uid[i]] = gen + 1
	_src = prev
	_process_dead()


# ================================================================ Outbreak

func _fill_outbreak(elite: bool, boss: bool) -> void:
	if not bal.get("outbreak", {}).get("enabled", false) or outbreak_t > 0.0 or outbreak >= 1.0 or _landing_clear:
		return
	if tut != null and tut.meter_locked():
		return  # the tutorial hands the meter over at its Surge beat
	var o: Dictionary = bal.outbreak
	var add := 1.0 / float(o.kills_to_fill)
	if elite:
		add = float(o.elite_fill)
	elif boss:
		add = float(o.boss_fill)
	outbreak = minf(1.0, outbreak + add * float(dm_power.get("surge_fill", 1.0)))
	if outbreak >= 0.9999:  # 120 x (1/120) adds up to 0.99999... in floats
		outbreak = 1.0
		_emit({"type": "outbreak_ready"})


## One more kill in the streak. Milestones (balance.streak.milestones, then
## every repeat_every after the last) emit a "streak" event and queue rewards.
## The streak buff tier for the current streak (balance.skill.streak_buffs).
func _update_streak_buff() -> void:
	var tiers: Array = skill.get("streak_buffs", [])
	var k := -1
	var n := streak - _power_from  # kills since your last hit (if hits reset the power)
	for j in tiers.size():
		if n >= int(tiers[j].at):
			k = j
	if k > streak_buff:
		_emit({"type": "streak_buff", "tier": k, "damage": float(tiers[k].get("damage", 0.0)), "speed": float(tiers[k].get("speed", 0.0)), "haste": float(tiers[k].get("haste", 0.0))})
	streak_buff = k


func _add_streak() -> void:
	var c: Dictionary = bal.streak
	streak = streak + 1 if streak > 0 and streak_t <= float(c.window_s) else 1
	streak_t = 0.0
	best_streak = maxi(best_streak, streak)
	_update_streak_buff()
	if is_streak_milestone(streak):
		_streak_hits.append(streak)
		_emit({"type": "streak", "n": streak, "tier": streak_tier(streak)})


func is_streak_milestone(n: int) -> bool:
	var c: Dictionary = bal.streak
	var ms: Array = c.milestones
	for m in ms:  # JSON numbers are floats: compare as ints
		if int(m) == n:
			return true
	var rep := int(c.get("repeat_every", 0))
	return rep > 0 and not ms.is_empty() and n > int(ms[-1]) and (n - int(ms[-1])) % rep == 0


## Index into balance.streak.tiers for a streak (-1 below the first tier).
func streak_tier(n: int) -> int:
	var tiers: Array = bal.streak.tiers
	var t := -1
	for k in tiers.size():
		if n >= int(tiers[k].at):
			t = k
	return t


## balance.streak.rewards: [{"at": 100, "pickup": "heal"}, {"at": 50,
## "outbreak": 0.25}, ...] fire when the streak reaches "at". Empty by
## default; add kinds here for future streak upgrades or abilities.
func _streak_rewards() -> void:
	var hits := _streak_hits.duplicate()
	_streak_hits.clear()
	for n: int in hits:
		for r in bal.streak.get("rewards", []):
			if int(r.at) != n:
				continue
			if r.has("pickup"):
				_apply_pickup(str(r.pickup), p_pos)
			if r.has("outbreak") and bal.outbreak.get("enabled", false) and outbreak_t <= 0.0:
				outbreak = minf(1.0, outbreak + float(r.outbreak))
				if outbreak >= 0.9999:
					outbreak = 1.0
					_emit({"type": "outbreak_ready"})
			_emit({"type": "streak_reward", "n": n, "reward": r})


func outbreak_ready() -> bool:
	return outbreak >= 1.0 and outbreak_t <= 0.0


## Shop "Pandemic Strain" (stat outbreak_tier): the first N entries of
## balance.outbreak.shop_tiers are merged over this run's Outbreak settings,
## in order (later tiers override earlier numbers). The World gets its own
## copy of the balance so the shared game data is never changed.
func _apply_outbreak_tiers() -> void:
	var n := int(stats.get("outbreak_tier", 0.0))
	var tiers: Array = bal.get("outbreak", {}).get("shop_tiers", [])
	if n <= 0 or tiers.is_empty():
		return
	var o: Dictionary = bal.outbreak.duplicate(true)
	for k in mini(n, tiers.size()):
		for key in tiers[k]:
			o[key] = tiers[k][key]
	bal = bal.duplicate()
	bal["outbreak"] = o


## Tapped by the player: a frenzy of faster weapons and extra damage.
func trigger_outbreak() -> bool:
	if state != "playing" or not outbreak_ready() or p_down > 0.0:
		return false
	outbreak = 0.0
	outbreak_t = float(bal.outbreak.duration_s) * float(dm_power.get("surge", 1.0))  # set first: its kills don't refill the meter
	outbreaks += 1
	# A harmless gold blast: every germ it reaches is coated in gold and pays
	# outbreak.gild_gold when killed (instead of the usual few cents).
	var gr := float(bal.outbreak.get("gild_radius", 0.0))
	var gilded := 0
	if gr > 0.0:
		_rebuild_grid()
		for i: int in query(p_pos, gr):
			if e_gild[i] == 0:
				e_gild[i] = 1
				gilded += 1
	_emit({"type": "outbreak_start", "pos": p_pos, "radius": gr, "gilded": gilded})
	if rift_on and rift_state == RIFT_NONE:
		rift_state = RIFT_PENDING
		rift_timer = rng.randf_range(float(bal.rift.delay_min_s), float(bal.rift.delay_max_s))
	# All the rare pickups at once (bomb + vacuum + heal), announced as one
	# Outbreak instead of three separate pickups.
	for kind in bal.outbreak.get("pickups", []):
		_apply_pickup(str(kind), p_pos, false, float(bal.outbreak.get("vacuum_radius", 0.0)), float(bal.outbreak.get("bomb_radius", 0.0)))
	return true


func _frenzy_speed() -> float:
	var f := float(bal.outbreak.weapon_speed) if outbreak_t > 0.0 else 1.0
	f *= 1.0 + skill_buff("haste")  # streak buffs
	f *= sym_weapon_speed  # Symptoms: Fever
	f *= float(dm_power.get("fire", 1.0))  # today's power: Double Time
	if perfect_t > 0.0:
		f *= float(skill.perfect_dodge.get("haste_mult", 1.0))
	return f


# ============================================================ Plague Trail

## Outbreak's effect: while active, the player drops a toxic trail; germs
## touching it are infected (damage over time, scaled to their max HP, much
## less for elites and bosses), and an infected germ that dies infects its
## neighbours. Checked on a short tick, not every frame.
func _update_plague(dt: float) -> void:
	if not bal.has("outbreak"):
		return
	var o: Dictionary = bal.outbreak
	if not bool(o.get("plague_trail", false)):
		return  # Plague Trail is switched off (kept for a possible return)
	# Age and drop old trail points.
	var life := float(o.get("trail_life_s", 0.0))
	var keep := 0
	for k in pt_pos.size():
		pt_age[k] += dt
		if pt_age[k] < life:
			pt_pos[keep] = pt_pos[k]
			pt_age[keep] = pt_age[k]
			keep += 1
	pt_pos.resize(keep)
	pt_age.resize(keep)
	if (outbreak_t > 0.0 or dm_power.has("trail")) and p_down <= 0.0:
		var spacing := float(o.get("trail_spacing", 22.0))
		if pt_pos.is_empty() or pt_pos[pt_pos.size() - 1].distance_squared_to(p_pos) >= spacing * spacing:
			pt_pos.append(p_pos)
			pt_age.append(0.0)
	_plague_tick += dt
	var tick := float(o.get("tick_s", 0.1))
	if _plague_tick < tick:
		return
	_plague_tick -= tick
	var infect := float(o.get("infect_s", 0.0))
	var r := float(o.get("trail_radius", 0.0))
	for p in pt_pos:
		for i: int in query(p, r):
			e_plague[i] = infect
	var frac := float(o.get("plague_dps_frac", 0.0)) * tick
	var any := false
	for i in e_pos.size():
		if e_plague[i] <= 0.0:
			continue
		e_plague[i] -= tick
		if e_team[i] != 0:
			continue
		var mult := 1.0
		if e_elite[i] == 1:
			mult = float(o.plague_elite_mult)
		elif _tbeh[e_type[i]] == BEH_BOSS:
			mult = float(o.plague_boss_mult)
		_damage(i, e_maxhp[i] * frac * mult, Vector2.ZERO, false, false)
		any = true
	if any:
		_process_dead()


## Extra kill-equivalents of gold from Outbreaks, on top of the normal
## per-kill gold: frenzy kills (gold_mult - 1 each) and gilded germs.
## Gilded germs pay gild_gold instead of gold_per_kill.
func bonus_gold_kills() -> float:
	var o: Dictionary = bal.get("outbreak", {})
	var per_kill := maxf(float(bal.economy.gold_per_kill), 0.0001)
	var gild := gilded_kills * (float(o.get("gild_gold", per_kill)) / per_kill - 1.0)
	return frenzy_kills * (float(o.get("gold_mult", 1.0)) - 1.0) + gild


## Gold earned so far this run (the HUD counter; results use the same maths).
func run_gold_now(won: bool = false) -> int:
	return Progression.run_gold(bal, kills, time, boss_killed, won, float(stats.gold_gain), bonus_gold_kills())


# =============================================================== Boss Rift

## Pending -> open (a portal spawn_min..spawn_max px away) -> touched -> arena.
func _update_rift_portal(dt: float) -> void:
	var c: Dictionary = bal.rift
	if rift_state == RIFT_PENDING:
		rift_timer -= dt
		if rift_timer <= 0.0:
			rift_pos = _rift_spot()
			rift_state = RIFT_OPEN
			rift_timer = float(c.open_s)
			rifts_opened += 1
			_emit({"type": "rift_open", "pos": rift_pos})
	elif rift_state == RIFT_OPEN:
		rift_timer -= dt
		if p_down <= 0.0 and p_pos.distance_squared_to(rift_pos) < float(c.touch_radius) ** 2:
			_rift_enter()
		elif rift_timer <= 0.0:
			rift_state = RIFT_NONE
			_emit({"type": "rift_closed", "pos": rift_pos})


## A spot spawn_min..spawn_max px from the player, inside the dish if any
## (and clear of the nucleus).
func _rift_spot() -> Vector2:
	var c: Dictionary = bal.rift
	var lo := float(c.spawn_min)
	var hi := float(c.spawn_max)
	var best := _in_dish(p_pos + Vector2.RIGHT * lo, 80.0)
	for k in 12:
		var a := rng.randf() * TAU
		var p := _in_dish(p_pos + Vector2(cos(a), sin(a)) * rng.randf_range(lo, hi), 80.0)
		if def_on and p.distance_to(core_pos) < core_r + 90.0:
			continue
		if p.distance_to(p_pos) >= lo:
			return p
		best = p
	return best


func _rift_enter() -> void:
	var c: Dictionary = bal.rift
	rift_state = RIFT_ACTIVE
	rifts_entered += 1
	rift_t = 0.0
	_rift_boss_dead = false
	_rift_return = p_pos
	outbreak_t = 0.0
	decoy_t = 0.0
	# Set the run's enemy shots aside and clear our bullets in flight.
	_rift_stash = [s_pos.duplicate(), s_vel.duplicate(), s_life.duplicate(), s_dmg.duplicate()]
	_clear_shots_and_bullets()
	p_pos = RIFT_CENTER + Vector2(0, float(c.arena_radius) * 0.45)
	p_vel = Vector2.ZERO
	var bc: Dictionary = c.boss
	_add_enemy("boss", RIFT_CENTER + Vector2(0, -float(c.arena_radius) * 0.35))
	var i := e_pos.size() - 1
	rift_uid = e_uid[i]
	var hp := maxf(float(bc.hp_min), rift_boss_dps_estimate() * float(bc.hp_seconds))
	e_hp[i] = hp
	e_maxhp[i] = hp
	e_spd[i] = 0.0
	rb_shot_t = float(bc.spread_every_s)
	rb_stun = 0.0
	m_state = 0
	m_wait = float(bc.missile.first_s)
	_rebuild_grid()
	_emit({"type": "rift_enter", "pos": p_pos, "boss_hp": hp})


func _clear_shots_and_bullets() -> void:
	s_pos.clear()
	s_vel.clear()
	s_life.clear()
	s_dmg.clear()
	b_pos.clear()
	b_vel.clear()
	b_dmg.clear()
	b_pierce.clear()
	b_life.clear()
	b_rad.clear()
	b_knock.clear()
	b_hits.clear()
	b_ally.clear()


## Rough single-target damage per second of your weapons (no AoE, Lab
## procs or dash): sizes the Rift boss and the HP floor of elites/bosses.
func player_dps_estimate() -> float:
	return rift_boss_dps_estimate()


## Strength of a weapon's evolution: base_power (evolutions.json) plus the
## shop's evo_<weapon> tiers. 1.0 = the evolution as originally tuned.
func evolution_power(weapon: String) -> float:
	var ev: Dictionary = evolution_defs.get(weapon, {})
	return float(ev.get("base_power", 1.0)) + float(stats.get("evo_" + weapon, 0.0))


## Same estimate (the Rift Carrier lasts about boss.hp_seconds against it).
func rift_boss_dps_estimate() -> float:
	var dps := 0.0
	for id in wstats:
		dps += _weapon_dps(id, wstats[id])
	for g in army:  # elites and bosses last as long with an Army behind you
		if g.alive and not g.w.is_empty():  # empty until its first step
			dps += _weapon_dps(g.weapon, g.w)
	return dps


func _weapon_dps(id: String, w: Dictionary) -> float:
	var cd := maxf(float(w.get("cooldown", 1.0)), 0.05)
	match id:
		"bolt":
			return float(w.damage) * float(w.count) / cd
		"orbit":
			return float(w.damage) * float(w.count) / maxf(float(w.hit_interval), 0.05) * 0.25
		"nova":
			return float(w.damage) * float(w.get("pulses", 1)) / cd * 0.6
		"chain":
			return float(w.damage) * float(w.get("forks", 1)) / cd
		"lash":
			return float(w.damage) * float(w.get("bites", 1)) / cd
		"mines":
			return float(w.damage) / cd * 0.7
		"tcells":
			return float(w.damage) * float(w.count) / (cd + 0.35)
		"ray":
			return float(w.damage) / (cd + float(w.get("charge_s", 0.0)))
	return 0.0


## Inside the arena (or the frozen grace after leaving it).
func _step_rift(dt: float, move: Vector2) -> void:
	if rift_grace > 0.0:
		# Everyone else is frozen; only you move (and dash) to get clear.
		rift_grace -= dt
		_update_player(dt, move)
		if rift_grace <= 0.0:
			rift_grace = 0.0
			_emit({"type": "rift_grace_end"})
		return
	var c: Dictionary = bal.rift
	rift_t += dt
	_src = "dash"
	_update_player(dt, move)
	_src = "power"
	_update_rift_power(dt)
	_src = "other"
	_rebuild_grid()
	_update_rift_boss(dt)
	if rift_state != RIFT_ACTIVE:
		return  # thrown out by the phage
	_update_weapons(dt)
	_src = "other"
	_update_bullets(dt)
	_update_enemy_shots(dt)
	_process_dead()
	if rift_state != RIFT_ACTIVE:
		return
	_contact_damage()
	if rift_state != RIFT_ACTIVE:
		return
	if _rift_boss_dead:
		_rift_win()
	elif rift_t >= float(c.duration_s):
		_rift_exit("timeout")


func rift_boss_index() -> int:
	if rift_uid < 0:
		return -1
	for i in e_pos.size():
		if e_uid[i] == rift_uid:
			return i
	return -1


## The Phage Carrier: drifts, keeping its distance; fires a weak spread now and
## then; launches one Seeker Phage at a time (track -> lock -> fire). A phage
## that hits the Carrier deals a big share of its HP and stuns it.
func _update_rift_boss(dt: float) -> void:
	var bi := rift_boss_index()
	boss_index = bi
	if bi < 0:
		m_state = 0
		return
	var bc: Dictionary = bal.rift.boss
	var mc: Dictionary = bc.missile
	if e_flash[bi] > 0.0:
		e_flash[bi] -= dt
	if e_hitcd[bi] > 0.0:
		e_hitcd[bi] -= dt
	var bp := e_pos[bi]
	bp += e_knock[bi] * dt
	e_knock[bi] *= maxf(0.0, 1.0 - 9.0 * dt)
	if rb_stun > 0.0:
		rb_stun -= dt
	else:
		# Drift in a slow loop near the middle (a steady target to bait the
		# phage into); back off if the player gets close.
		var want := RIFT_CENTER + Vector2(cos(rift_t * 0.35), sin(rift_t * 0.5)) * float(bc.wander_radius)
		var off := bp - p_pos
		if off.length() < float(bc.keep_distance):
			want = bp + off.normalized() * 60.0
		bp += (want - bp).limit_length(float(bc.speed) * dt)
		rb_shot_t -= dt
		if rb_shot_t <= 0.0:
			rb_shot_t = float(bc.spread_every_s)
			var dir := (p_pos - bp).normalized()
			var n := int(bc.spread_count)
			for k in n:
				var ang := deg_to_rad(float(bc.spread_angle)) * (k - (n - 1) / 2.0)
				_enemy_shot(bp, dir.rotated(ang), float(bc.spread_speed), float(bc.spread_damage) * _dmg_mult())
	e_pos[bi] = _in_dish(bp, e_rad[bi])
	bp = e_pos[bi]
	# Seeker Phage.
	match m_state:
		0:
			m_wait -= dt
			if m_wait <= 0.0 and rb_stun <= 0.0:
				m_state = 1
				m_t = 0.0
				m_pos = bp
				m_dir = (p_pos - bp).normalized()
				_emit({"type": "missile_launch", "pos": m_pos})
		1:
			m_t += dt
			var want := (p_pos - m_pos).normalized()
			var turn := float(mc.turn_rate) * dt
			m_dir = m_dir.rotated(clampf(m_dir.angle_to(want), -turn, turn))
			m_pos += m_dir * float(mc.track_speed) * dt
			if (m_t >= float(mc.min_track_s) and m_pos.distance_to(p_pos) < float(mc.lock_distance)) or m_t >= float(mc.track_s):
				m_state = 2
				m_t = 0.0
				m_dir = (p_pos - m_pos).normalized()
				_emit({"type": "missile_lock", "pos": m_pos})
		2:
			m_t += dt
			if m_t >= float(mc.lock_s):
				m_state = 3
				m_t = 0.0
				_emit({"type": "missile_fire", "pos": m_pos})
		3:
			m_t += dt
			var stp := m_dir * float(mc.fire_speed) * dt
			var steps := maxi(1, ceili(stp.length() / 20.0))  # no tunnelling at full speed
			var mr := float(mc.radius)
			for k in steps:
				m_pos += stp / steps
				if m_pos.distance_to(e_pos[bi]) < e_rad[bi] + mr:
					var dmg := e_maxhp[bi] * float(mc.boss_damage_frac)
					_src = "missile"
					_damage(bi, dmg, m_dir * 300.0)
					_src = "other"
					rb_stun = float(mc.stun_s)
					missile_hits_boss += 1
					_emit({"type": "missile_hit_boss", "pos": m_pos, "amount": dmg})
					_end_missile()
					return
				if p_iframes <= 0.0 and p_dash_t <= 0.0 and m_pos.distance_to(p_pos) < p_radius + mr:
					var dmult := _dmg_mult() * float(bal.get("difficulty", {}).get("damage_taken_mult", 1.0))
					var raw := p_max_hp * float(mc.player_damage_frac) / maxf(dmult, 0.01)
					var hit_at := m_pos
					_emit({"type": "missile_hit_player", "pos": hit_at})
					_end_missile()
					_hurt(raw, "missile", hit_at - m_dir * 10.0)
					return
			if m_t >= float(mc.fire_s) or m_pos.distance_to(RIFT_CENTER) > float(bal.rift.arena_radius) + 120.0:
				_emit({"type": "missile_miss", "pos": m_pos})
				_end_missile()


func _end_missile() -> void:
	m_state = 0
	m_wait = float(bal.rift.boss.missile.gap_s)


func _rift_win() -> void:
	rifts_won += 1
	_grant_rift_power()
	_rift_exit("won")


## Back to the run where you left it. Everything else stays frozen for a moment
## (longer after an ejection at 1 HP) so you can get your bearings.
func _rift_exit(reason: String) -> void:
	var c: Dictionary = bal.rift
	var bi := rift_boss_index()
	if bi >= 0:
		_remove_enemy(bi)
	rift_uid = -1
	boss_index = -1
	m_state = 0
	_clear_shots_and_bullets()
	if _rift_stash.size() == 4:
		s_pos = _rift_stash[0]
		s_vel = _rift_stash[1]
		s_life = _rift_stash[2]
		s_dmg = _rift_stash[3]
	_rift_stash = []
	p_pos = _rift_return
	p_vel = Vector2.ZERO
	rift_state = RIFT_NONE
	rift_ejected = reason == "eject"
	rift_grace = float(c.eject_grace_s) if rift_ejected else float(c.exit_freeze_s)
	if rift_ejected:
		rifts_ejected += 1
		p_iframes = maxf(p_iframes, rift_grace + 0.5)
	elif reason == "timeout":
		rifts_timeout += 1
	_rebuild_grid()
	_emit({"type": "rift_exit", "reason": reason, "pos": p_pos, "grace": rift_grace, "power": rift_power, "level": rift_power_lv})


## Rift Power from your strongest weapon (highest level; ties at random).
## The same power again levels it up (max_level in data); a different one
## replaces it. The meter starts full.
func _grant_rift_power() -> void:
	var c: Dictionary = bal.rift
	var best := -1
	var cands := []
	for u in upgrade_list:
		if u.type != "weapon" or not owned.has(u.id) or not c.weapon_power.has(u.id):
			continue
		var lv := int(owned[u.id])
		if lv > best:
			best = lv
			cands = [u.id]
		elif lv == best:
			cands.append(u.id)
	if cands.is_empty():
		return
	var weapon: String = cands[rng.randi() % cands.size()]
	var pw: String = c.weapon_power[weapon]
	if pw == rift_power:
		rift_power_lv = mini(rift_power_lv + 1, int(c.powers[pw].max_level))
	else:
		rift_power = pw
		rift_power_lv = 1
	rp_kills = rift_power_cost()
	_emit({"type": "rift_power", "power": rift_power, "level": rift_power_lv, "weapon": weapon})


func rift_power_cost() -> float:
	if rift_power == "":
		return INF
	var pc: Dictionary = bal.rift.powers[rift_power]
	return maxf(1.0, round(float(pc.kills) * pow(float(pc.kills_per_level_mult), rift_power_lv - 1)))


func rift_power_ready() -> bool:
	return rift_power != "" and rp_kills >= rift_power_cost() and state == "playing" and p_down <= 0.0 and rift_grace <= 0.0


## Damage of a power hit: scaled like the dash (keeps up with enemy HP), your
## might, and +level_damage per level above 1.
func _rp_damage(base: float) -> float:
	var pc: Dictionary = bal.rift.powers[rift_power]
	return base * _power_scale() * (1.0 + float(stats.might)) * (1.0 + float(pc.level_damage) * (rift_power_lv - 1))


## Tap: fire the Rift Power (the meter refills with kills).
func use_rift_power() -> bool:
	if not rift_power_ready():
		return false
	rp_kills = 0.0
	rp_uses += 1
	var pc: Dictionary = bal.rift.powers[rift_power]
	_rebuild_grid()
	_src = "power"
	match rift_power:
		"lance":
			# A long straight bolt of lightning where you're heading.
			var d := p_facing.normalized() if p_facing != Vector2.ZERO else Vector2.RIGHT
			var length := float(pc.length) * (1.0 + 0.15 * (rift_power_lv - 1))
			var width := float(pc.width)
			var a := p_pos
			var b := p_pos + d * length
			var dmg := _rp_damage(float(pc.damage))
			for i: int in query((a + b) / 2.0, length / 2.0 + width):
				var cp := Geometry2D.get_closest_point_to_segment(e_pos[i], a, b)
				if cp.distance_to(e_pos[i]) <= width + e_rad[i]:
					var side := 140.0 if (e_pos[i] - cp).dot(d.orthogonal()) > 0.0 else -140.0
					_damage(i, dmg, d.orthogonal() * side)
			_emit({"type": "power_lance", "from": a, "to": b, "width": width})
		"barrage":
			_rp_barrage(pc)
			_rp_barrage_t = float(pc.wave_gap_s)
		"phalanx":
			_rp_phalanx_t = float(pc.duration_s)
			_emit({"type": "power_phalanx", "pos": p_pos})
		"heatwave":
			_rp_heat_n = int(pc.pulses)
			_rp_heat_t = 0.0
	_src = "other"
	_process_dead()
	_emit({"type": "rift_power_used", "power": rift_power, "pos": p_pos})
	return true


func _rp_barrage(pc: Dictionary) -> void:
	var n := int(pc.bolts)
	var w := {"damage": _rp_damage(float(pc.damage)), "pierce": int(pc.pierce), "range": float(pc.range), "speed": float(pc.speed), "size": float(pc.size), "knockback": 180.0}
	var off := rng.randf() * TAU
	for k in n:
		var a := off + TAU * k / n
		_spawn_bullet(Vector2(cos(a), sin(a)) * float(pc.speed), w)
		if b_ally.size() > 0:
			b_ally[b_ally.size() - 1] = 3  # damage counts as the Rift Power
	_emit({"type": "power_barrage", "pos": p_pos})


## Multi-step powers: barrage's second ring, heatwave pulses, phalanx orbs.
func _update_rift_power(dt: float) -> void:
	phalanx_points.clear()
	if rift_power == "":
		return
	var pc: Dictionary = bal.rift.powers[rift_power]
	if _rp_barrage_t > 0.0:
		_rp_barrage_t -= dt
		if _rp_barrage_t <= 0.0:
			_rp_barrage_t = -1.0
			_rp_barrage(pc)
	if _rp_heat_n > 0:
		_rp_heat_t -= dt
		if _rp_heat_t <= 0.0:
			var k := int(pc.pulses) - _rp_heat_n
			_rp_heat_n -= 1
			_rp_heat_t = float(pc.pulse_gap_s)
			var w := {"damage": _rp_damage(float(pc.damage)), "area": float(pc.area) + float(pc.area_step) * k, "knockback": float(pc.knockback)}
			_rebuild_grid()
			_fire_nova(w)
			_process_dead()
	if _rp_phalanx_t > 0.0:
		_rp_phalanx_t -= dt
		_rp_phalanx_ang += float(pc.spin) * dt
		var life := 1.0 - _rp_phalanx_t / float(pc.duration_s)
		var r := lerpf(float(pc.radius_from), float(pc.radius_to), clampf(life * 1.6, 0.0, 1.0))
		var n := int(pc.orbs)
		var dmg := _rp_damage(float(pc.damage))
		_rebuild_grid()
		for j in n:
			var a := _rp_phalanx_ang + TAU * j / n
			var c: Vector2 = p_pos + Vector2(cos(a), sin(a)) * r
			phalanx_points.append(c)
			_block_shots(c, float(pc.size))
			for i: int in query(c, float(pc.size)):
				if e_hitcd[i] <= 0.0 and e_hp[i] > 0.0:
					e_hitcd[i] = float(pc.hit_interval)
					_damage(i, dmg, (e_pos[i] - p_pos).normalized() * 220.0)
		_process_dead()
