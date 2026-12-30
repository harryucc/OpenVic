#include "BattleSingleton.hpp"

#include <algorithm>
#include <span>

#include <godot_cpp/core/error_macros.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>

#include <openvic-simulation/country/CountryInstance.hpp>
#include <openvic-simulation/map/ProvinceInstance.hpp>
#include <openvic-simulation/military/Battle.hpp>
#include <openvic-simulation/military/UnitInstanceGroup.hpp>

#include "openvic-extension/classes/GUINode.hpp"
#include "openvic-extension/core/Bind.hpp"
#include "openvic-extension/core/Convert.hpp"
#include "openvic-extension/singletons/GameSingleton.hpp"
#include "openvic-extension/singletons/PlayerSingleton.hpp"
#include "openvic-extension/utility/Utilities.hpp"

using namespace godot;
using namespace OpenVic;

static_assert(static_cast<int32_t>(battle_result_t::ATTACKER_WON) == BattleSingleton::RESULT_ATTACKER_WON);
static_assert(static_cast<int32_t>(battle_result_t::DEFENDER_WON) == BattleSingleton::RESULT_DEFENDER_WON);
static_assert(static_cast<int32_t>(battle_result_t::NO_WINNER) == BattleSingleton::RESULT_NO_WINNER);

using countries_t = std::span<CountryInstance const* const>;

void BattleSingleton::_bind_methods() {
	OV_BIND_METHOD(BattleSingleton::get_map_battles);
	OV_BIND_METHOD(BattleSingleton::get_player_battles, { "report_days" });
	OV_BIND_METHOD(BattleSingleton::get_battle, { "battle_id" });

	BIND_ENUM_CONSTANT(RESULT_ATTACKER_WON);
	BIND_ENUM_CONSTANT(RESULT_DEFENDER_WON);
	BIND_ENUM_CONSTANT(RESULT_NO_WINNER);
}

BattleSingleton* BattleSingleton::get_singleton() {
	return singleton;
}

BattleSingleton::BattleSingleton() {
	ERR_FAIL_COND(singleton != nullptr);
	singleton = this;
}

BattleSingleton::~BattleSingleton() {
	ERR_FAIL_COND(singleton != this);
	singleton = nullptr;
}

static bool contains(countries_t countries, CountryInstance const* country) {
	return std::find(countries.begin(), countries.end(), country) != countries.end();
}

// Armies have one strength for every thousand men
static int64_t get_men(fixed_point_t strength) {
	return (strength * 1000).round<int64_t>();
}

namespace {
	struct side_state_t {
		fixed_point_t strength;
		fixed_point_t organisation;
		fixed_point_t max_organisation;

		fixed_point_t get_organisation_proportion() const {
			return max_organisation > 0 ? organisation / max_organisation : fixed_point_t::_0;
		}
	};
}

static side_state_t get_state(UnitInstanceManager& units, BattleSide const& side) {
	side_state_t state {};
	for (const unique_id_t army_id : side.get_armies()) {
		UnitInstanceGroup const* army = units.get_unit_instance_group_by_unique_id(army_id);
		if (army == nullptr) {
			continue;
		}
		for (UnitInstance const& unit : army->get_units()) {
			state.strength += unit.get_strength();
			state.organisation += unit.get_organisation();
			state.max_organisation += unit.get_max_organisation();
		}
	}
	return state;
}

static String get_location_name(Object const& translation_object, ProvinceInstance const& province) {
	return translation_object.tr(GUINode::format_province_name(convert_to<String>(province.get_identifier())));
}

TypedArray<Dictionary> BattleSingleton::get_map_battles() const {
	TypedArray<Dictionary> battles;
	GameSingleton const& game_singleton = *GameSingleton::get_singleton();
	InstanceManager* instance_manager = GameSingleton::get_singleton()->get_instance_manager();
	if (instance_manager == nullptr) {
		return battles;
	}
	CountryInstance const* player_country = PlayerSingleton::get_singleton()->get_player_country();
	UnitInstanceManager& units = instance_manager->get_unit_instance_manager();

	for (Battle const& battle : instance_manager->get_battle_manager().get_battles()) {
		// Organisation decides who has to retreat
		const fixed_point_t attackers = get_state(units, battle.get_attacker()).get_organisation_proportion();
		const fixed_point_t defenders = get_state(units, battle.get_defender()).get_organisation_proportion();

		Dictionary dict;
		dict["id"] = static_cast<int64_t>(battle.get_id());
		dict["position"] =
			game_singleton.normalise_map_position(battle.get_province().province_definition.get_unit_position());
		dict["is_player"] = contains(battle.get_attacker().get_countries(), player_country)
			|| contains(battle.get_defender().get_countries(), player_country);
		dict["progress"] = attackers + defenders > 0
			? static_cast<real_t>(attackers / (attackers + defenders))
			: static_cast<real_t>(0.5);
		battles.push_back(dict);
	}
	return battles;
}

TypedArray<Dictionary> BattleSingleton::get_player_battles(int32_t report_days) const {
	TypedArray<Dictionary> battles;
	InstanceManager* instance_manager = GameSingleton::get_singleton()->get_instance_manager();
	CountryInstance const* player_country = PlayerSingleton::get_singleton()->get_player_country();
	if (instance_manager == nullptr || player_country == nullptr) {
		return battles;
	}

	const auto add_battle = [&](
		unique_id_t id, ProvinceInstance const& province, countries_t attackers, countries_t defenders,
		battle_result_t const* result
	) -> void {
		const bool is_attacker = contains(attackers, player_country);
		if (!is_attacker && !contains(defenders, player_country)) {
			return;
		}
		Dictionary dict;
		dict["id"] = static_cast<int64_t>(id);
		dict["location"] = get_location_name(*this, province);
		if (result != nullptr) {
			dict["won"] = *result == (is_attacker ? battle_result_t::ATTACKER_WON : battle_result_t::DEFENDER_WON);
			dict["result"] = static_cast<int32_t>(*result);
		}
		battles.push_back(dict);
	};

	BattleManager const& battle_manager = instance_manager->get_battle_manager();
	for (Battle const& battle : battle_manager.get_battles()) {
		add_battle(
			battle.get_id(), battle.get_province(), battle.get_attacker().get_countries(),
			battle.get_defender().get_countries(), nullptr
		);
	}
	for (BattleReport const& report : battle_manager.get_reports()) {
		if ((instance_manager->get_today() - report.end_date).to_int() <= report_days) {
			add_battle(report.id, *report.province, report.attackers, report.defenders, &report.result);
		}
	}
	return battles;
}

static Dictionary get_side(
	Object const& translation_object, countries_t countries, CountryInstance const* player_country,
	fixed_point_t initial_strength, fixed_point_t losses
) {
	Dictionary dict;
	PackedStringArray names;
	for (CountryInstance const* country : countries) {
		names.push_back(Utilities::get_country_name(translation_object, *country));
	}
	dict["countries"] = names;
	dict["colour"] = countries.empty() ? Color {} : convert_to<Color>(countries.front()->get_colour());
	dict["is_player"] = contains(countries, player_country);
	dict["initial_men"] = get_men(initial_strength);
	dict["losses"] = get_men(losses);
	return dict;
}

// One entry per place, from 0 to 1 for the organisation of the regiment there or -1 if it's empty
static PackedFloat32Array get_line(UnitInstanceManager& units, std::span<const unique_id_t> line) {
	PackedFloat32Array organisations;
	for (const unique_id_t id : line) {
		UnitInstance const* unit = id != 0 ? units.get_unit_instance_by_unique_id(id) : nullptr;
		organisations.push_back(
			unit != nullptr && unit->get_max_organisation() > 0
				? static_cast<real_t>(unit->get_organisation() / unit->get_max_organisation())
				: static_cast<real_t>(-1)
		);
	}
	return organisations;
}

Dictionary BattleSingleton::get_battle(int64_t battle_id) const {
	InstanceManager* instance_manager = GameSingleton::get_singleton()->get_instance_manager();
	if (instance_manager == nullptr) {
		return {};
	}
	CountryInstance const* player_country = PlayerSingleton::get_singleton()->get_player_country();
	UnitInstanceManager& units = instance_manager->get_unit_instance_manager();
	BattleManager const& battle_manager = instance_manager->get_battle_manager();

	Dictionary dict;
	for (Battle const& battle : battle_manager.get_battles()) {
		if (static_cast<int64_t>(battle.get_id()) != battle_id) {
			continue;
		}
		dict["is_over"] = false;
		dict["location"] = get_location_name(*this, battle.get_province());
		dict["start_date"] = Utilities::date_to_string(battle.get_start_date());
		dict["days"] = battle.get_days();
		for (const bool is_attacker : { true, false }) {
			BattleSide const& side = is_attacker ? battle.get_attacker() : battle.get_defender();
			Dictionary side_dict = get_side(
				*this, side.get_countries(), player_country, side.get_initial_strength(), side.get_losses()
			);
			const side_state_t state = get_state(units, side);
			side_dict["men"] = get_men(state.strength);
			side_dict["organisation"] = static_cast<real_t>(state.get_organisation_proportion());
			side_dict["dice"] = side.get_dice();
			side_dict["bonus"] = side.get_bonus();
			LeaderInstance const* leader = battle_manager.find_leader(side, is_attacker);
			side_dict["leader"] = leader != nullptr ? convert_to<String>(leader->get_name()) : String {};
			side_dict["front"] = get_line(units, side.get_front());
			side_dict["back"] = get_line(units, side.get_back());
			dict[is_attacker ? "attacker" : "defender"] = side_dict;
		}
		return dict;
	}

	for (BattleReport const& report : battle_manager.get_reports()) {
		if (static_cast<int64_t>(report.id) != battle_id) {
			continue;
		}
		dict["is_over"] = true;
		dict["location"] = get_location_name(*this, *report.province);
		dict["start_date"] = Utilities::date_to_string(report.start_date);
		dict["end_date"] = Utilities::date_to_string(report.end_date);
		dict["result"] = static_cast<int32_t>(report.result);
		dict["attacker"] = get_side(
			*this, report.attackers, player_country, report.attacker_strength, report.attacker_losses
		);
		dict["defender"] = get_side(
			*this, report.defenders, player_country, report.defender_strength, report.defender_losses
		);
		return dict;
	}
	return {};
}
