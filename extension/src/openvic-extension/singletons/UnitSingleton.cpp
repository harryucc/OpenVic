#include "UnitSingleton.hpp"

#include <algorithm>
#include <vector>

#include <godot_cpp/core/error_macros.hpp>
#include <godot_cpp/variant/packed_color_array.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/typed_array.hpp>

#include <openvic-simulation/country/CountryInstance.hpp>
#include <openvic-simulation/map/ProvinceInstance.hpp>
#include <openvic-simulation/military/Battle.hpp>
#include <openvic-simulation/misc/GameAction.hpp>
#include <openvic-simulation/population/Pop.hpp>

#include "openvic-extension/classes/GUINode.hpp"
#include "openvic-extension/core/Bind.hpp"
#include "openvic-extension/core/Convert.hpp"
#include "openvic-extension/singletons/GameSingleton.hpp"
#include "openvic-extension/singletons/PlayerSingleton.hpp"
#include "openvic-extension/utility/Utilities.hpp"

using namespace godot;
using namespace OpenVic;

void UnitSingleton::_bind_methods() {
	OV_BIND_METHOD(UnitSingleton::get_map_units);
	OV_BIND_METHOD(UnitSingleton::get_group, { "group_id" });
	OV_BIND_METHOD(UnitSingleton::get_group_path, { "group_id" });
	OV_BIND_METHOD(UnitSingleton::move_groups, { "group_ids", "province_number", "append" });
	OV_BIND_METHOD(UnitSingleton::stop_groups, { "group_ids" });
	OV_BIND_METHOD(UnitSingleton::split_group, { "group_id" });
	OV_BIND_METHOD(UnitSingleton::merge_groups, { "group_ids" });
	OV_BIND_METHOD(UnitSingleton::detach_units, { "unit_ids" });

	BIND_ENUM_CONSTANT(FLAG_PLAYER);
	BIND_ENUM_CONSTANT(FLAG_NAVY);
	BIND_ENUM_CONSTANT(FLAG_MOVING);
}

UnitSingleton* UnitSingleton::get_singleton() {
	return singleton;
}

UnitSingleton::UnitSingleton() {
	ERR_FAIL_COND(singleton != nullptr);
	singleton = this;
}

UnitSingleton::~UnitSingleton() {
	ERR_FAIL_COND(singleton != this);
	singleton = nullptr;
}

// Also true for the armies of allies who let the player command them. Orders are given in the name of their own country.
static bool is_led_by(CountryInstance const& country, CountryInstance const* player_country) {
	return player_country != nullptr && (&country == player_country || player_country->is_commanding_units(country));
}

UnitInstanceGroup* UnitSingleton::get_player_group(int64_t group_id) {
	InstanceManager* instance_manager = GameSingleton::get_singleton()->get_instance_manager();
	CountryInstance const* player_country = PlayerSingleton::get_singleton()->get_player_country();
	if (instance_manager == nullptr || player_country == nullptr) {
		return nullptr;
	}

	UnitInstanceGroup* group = instance_manager->get_unit_instance_manager().get_unit_instance_group_by_unique_id(group_id);
	return group != nullptr && is_led_by(group->get_country(), player_country) ? group : nullptr;
}

Vector2 UnitSingleton::get_map_position(UnitInstanceGroup const& group, ProvinceInstance const& province) {
	GameSingleton const& game_singleton = *GameSingleton::get_singleton();
	ProvinceDefinition const& definition = province.province_definition;

	// Ships on land are in the port
	if (group.branch == unit_branch_t::NAVAL && !definition.is_water()) {
		fvec2_t const* port_position = definition.get_building_position(
			game_singleton.get_definition_manager().get_economy_manager().get_building_type_manager().get_port_building_type()
		);
		if (port_position != nullptr) {
			return game_singleton.normalise_map_position(*port_position);
		}
	}

	return game_singleton.normalise_map_position(definition.get_unit_position());
}

Dictionary UnitSingleton::get_map_units() const {
	static const StringName ids_key = "ids";
	static const StringName provinces_key = "provinces";
	static const StringName positions_key = "positions";
	static const StringName colours_key = "colours";
	static const StringName unit_counts_key = "unit_counts";
	static const StringName organisations_key = "organisations";
	static const StringName flags_key = "flags";

	InstanceManager const* instance_manager = GameSingleton::get_singleton()->get_instance_manager();
	ERR_FAIL_NULL_V(instance_manager, {});
	CountryInstance const* player_country = PlayerSingleton::get_singleton()->get_player_country();

	PackedInt64Array ids;
	PackedInt32Array provinces, unit_counts, flags;
	PackedVector2Array positions;
	PackedColorArray colours;
	PackedFloat32Array organisations;

	const auto add_groups = [&](auto const& groups) -> void {
		for (UnitInstanceGroup const& group : groups) {
			if (group.empty()) {
				continue;
			}
			ProvinceInstance const& location = group.get_location();
			CountryInstance const& country = group.get_country();
			ids.push_back(group.unique_id);
			provinces.push_back(location.province_definition.get_province_number());
			positions.push_back(get_map_position(group, location));
			colours.push_back(convert_to<Color>(country.get_colour()));
			unit_counts.push_back(group.get_unit_count());
			organisations.push_back(static_cast<real_t>(group.get_organisation_proportion()));
			flags.push_back(
				(is_led_by(country, player_country) ? FLAG_PLAYER : 0) | (group.branch == unit_branch_t::NAVAL ? FLAG_NAVY : 0)
				| (group.is_moving() ? FLAG_MOVING : 0)
			);
		}
	};
	UnitInstanceManager const& unit_instance_manager = instance_manager->get_unit_instance_manager();
	add_groups(unit_instance_manager.get_armies());
	add_groups(unit_instance_manager.get_navies());

	Dictionary units;
	units[ids_key] = ids;
	units[provinces_key] = provinces;
	units[positions_key] = positions;
	units[colours_key] = colours;
	units[unit_counts_key] = unit_counts;
	units[organisations_key] = organisations;
	units[flags_key] = flags;
	return units;
}

// Armies have one strength for every thousand men
static int64_t get_men(fixed_point_t strength) {
	return (strength * 1000).truncate<int64_t>();
}

Dictionary UnitSingleton::get_group(int64_t group_id) const {
	static const StringName id_key = "id";
	static const StringName name_key = "name";
	static const StringName is_navy_key = "is_navy";
	static const StringName leader_key = "leader";
	static const StringName location_key = "location";
	static const StringName province_key = "province";
	static const StringName destination_key = "destination";
	static const StringName arrival_date_key = "arrival_date";
	static const StringName step_progress_key = "step_progress";
	static const StringName organisation_key = "organisation";
	static const StringName strength_key = "strength";
	static const StringName men_key = "men";
	static const StringName type_key = "type";
	static const StringName units_key = "units";
	static const StringName siege_progress_key = "siege_progress";
	static const StringName is_fighting_key = "is_fighting";
	static const StringName is_retreating_key = "is_retreating";

	UnitInstanceGroup const* group = get_player_group(group_id);
	if (group == nullptr) {
		return {};
	}
	const bool is_navy = group->branch == unit_branch_t::NAVAL;

	Dictionary info;
	info[id_key] = group_id;
	info[name_key] = convert_to<String>(group->get_name());
	info[is_navy_key] = is_navy;
	info[leader_key] = group->get_leader() != nullptr ? convert_to<String>(group->get_leader()->get_name()) : String {};
	info[location_key] = tr(GUINode::format_province_name(convert_to<String>(group->get_location().get_identifier())));
	info[province_key] = static_cast<int32_t>(group->get_location().province_definition.get_province_number());
	info[organisation_key] = static_cast<real_t>(group->get_organisation_proportion());
	info[strength_key] = static_cast<real_t>(group->get_strength_proportion());
	if (!is_navy) {
		info[men_key] = get_men(group->get_total_strength());
	}

	info[is_fighting_key] = group->is_in_combat();
	info[is_retreating_key] = group->is_retreating();

	if (group->is_moving()) {
		info[destination_key] = tr(GUINode::format_province_name(
			convert_to<String>(group->get_movement_destination_province()->get_identifier())
		));
		info[arrival_date_key] = Utilities::date_to_string(group->get_movement_arrival_date());
		info[step_progress_key] = group->get_movement_required() > 0
			? static_cast<real_t>(group->get_movement_progress() / group->get_movement_required())
			: static_cast<real_t>(0);
	}

	CountryInstance const* controller = group->get_location().get_controller();
	if (!is_navy && !group->is_moving() && controller != nullptr && group->get_country().is_at_war_with(*controller)) {
		info[siege_progress_key] = static_cast<real_t>(group->get_location().get_siege_progress());
	}

	TypedArray<Dictionary> units;
	for (UnitInstance const& unit : group->get_units()) {
		Dictionary unit_info;
		unit_info[id_key] = static_cast<int64_t>(unit.unique_id);
		String unit_name = convert_to<String>(unit.get_name());
		// Recruited units have no name yet, so tell where a regiment comes from
		if (unit_name.is_empty() && !is_navy) {
			Pop const* pop = static_cast<RegimentInstance const&>(unit).get_pop();
			if (pop != nullptr) {
				unit_name = tr(GUINode::format_province_name(convert_to<String>(pop->get_location().get_identifier())));
			}
		}
		unit_info[name_key] = unit_name;
		unit_info[type_key] = tr(convert_to<String>(unit.unit_type.get_identifier()));
		unit_info[organisation_key] = unit.get_max_organisation() > 0
			? static_cast<real_t>(unit.get_organisation() / unit.get_max_organisation())
			: static_cast<real_t>(0);
		unit_info[strength_key] = unit.get_max_strength() > 0
			? static_cast<real_t>(unit.get_strength() / unit.get_max_strength())
			: static_cast<real_t>(0);
		units.push_back(unit_info);
	}
	info[units_key] = units;

	return info;
}

PackedVector2Array UnitSingleton::get_group_path(int64_t group_id) const {
	UnitInstanceGroup const* group = get_player_group(group_id);
	if (group == nullptr || !group->is_moving()) {
		return {};
	}

	PackedVector2Array path;
	path.push_back(get_map_position(*group, group->get_location()));
	for (ProvinceInstance const& province : group->get_path()) {
		path.push_back(get_map_position(*group, province));
	}
	return path;
}

bool UnitSingleton::move_groups(PackedInt64Array const& group_ids, int32_t province_number, bool append) const {
	InstanceManager* instance_manager = GameSingleton::get_singleton()->get_instance_manager();
	ERR_FAIL_NULL_V(instance_manager, false);
	MapInstance& map_instance = instance_manager->get_map_instance();
	ProvinceInstance const* destination = map_instance.get_province_instance_from_number(province_number);
	if (destination == nullptr) {
		return false;
	}

	UnitMovement const& movement = instance_manager->get_unit_instance_manager().get_movement();
	bool can_move = false;
	for (const int64_t group_id : group_ids) {
		UnitInstanceGroup const* group = get_player_group(group_id);
		if (group == nullptr || group->is_retreating()) {
			continue;
		}
		if (
			group->is_in_combat() && (
				append || &group->get_location() == destination || (
					instance_manager->get_today() - *group->get_combat_since()
				).to_int() < BattleManager::MIN_DAYS_BEFORE_RETREAT
			)
		) {
			continue;
		}
		// Checked here too, as orders are carried out later and can't say that they failed
		ProvinceInstance const& start = append && group->is_moving()
			? *group->get_movement_destination_province()
			: group->get_location();
		if (&start != destination && movement.find_path(map_instance, *group, start, *destination).empty()) {
			continue;
		}
		can_move = true;
		instance_manager->queue_game_action<move_unit_group_argument_t>(
			group->get_country().index, group->unique_id, destination->index, append
		);
	}
	return can_move;
}

void UnitSingleton::stop_groups(PackedInt64Array const& group_ids) const {
	InstanceManager* instance_manager = GameSingleton::get_singleton()->get_instance_manager();
	ERR_FAIL_NULL(instance_manager);
	for (const int64_t group_id : group_ids) {
		UnitInstanceGroup const* group = get_player_group(group_id);
		if (group != nullptr && group->is_moving()) {
			instance_manager->queue_game_action<move_unit_group_argument_t>(
				group->get_country().index, group->unique_id, group->get_location().index, false
			);
		}
	}
}

void UnitSingleton::split_group(int64_t group_id) const {
	InstanceManager* instance_manager = GameSingleton::get_singleton()->get_instance_manager();
	ERR_FAIL_NULL(instance_manager);
	UnitInstanceGroup const* group = get_player_group(group_id);
	if (group != nullptr) {
		instance_manager->queue_game_action<split_unit_group_argument_t>(group->get_country().index, group->unique_id);
	}
}

void UnitSingleton::merge_groups(PackedInt64Array const& group_ids) const {
	InstanceManager* instance_manager = GameSingleton::get_singleton()->get_instance_manager();
	ERR_FAIL_NULL(instance_manager);

	std::vector<UnitInstanceGroup const*> targets;
	for (const int64_t group_id : group_ids) {
		UnitInstanceGroup const* group = get_player_group(group_id);
		if (group == nullptr) {
			continue;
		}
		const auto target = std::find_if(
			targets.begin(), targets.end(), [group](UnitInstanceGroup const* other) -> bool {
				return other->branch == group->branch && &other->get_location() == &group->get_location();
			}
		);
		if (target == targets.end()) {
			targets.push_back(group);
		} else {
			instance_manager->queue_game_action<merge_unit_groups_argument_t>(
				group->get_country().index, (*target)->unique_id, group->unique_id
			);
		}
	}
}

void UnitSingleton::detach_units(PackedInt64Array const& unit_ids) const {
	InstanceManager* instance_manager = GameSingleton::get_singleton()->get_instance_manager();
	ERR_FAIL_NULL(instance_manager);
	CountryInstance const* player_country = PlayerSingleton::get_singleton()->get_player_country();
	ERR_FAIL_NULL(player_country);
	if (unit_ids.is_empty()) {
		return;
	}

	// All of them are in one group, which can belong to an ally that the player commands
	CountryInstance const* owner = nullptr;
	const unique_id_t first_id = static_cast<unique_id_t>(unit_ids[0]);
	for (auto const& [group_id, group] : instance_manager->get_unit_instance_manager().get_unit_instance_group_map()) {
		for (UnitInstance const& unit : group.get().get_units()) {
			if (unit.unique_id == first_id) {
				owner = &group.get().get_country();
				break;
			}
		}
		if (owner != nullptr) {
			break;
		}
	}
	if (owner == nullptr || !is_led_by(*owner, player_country)) {
		return;
	}

	// The first unit starts the new group and the others follow it
	for (const int64_t unit_id : unit_ids) {
		instance_manager->queue_game_action<transfer_unit_argument_t>(
			owner->index, static_cast<unique_id_t>(unit_id), first_id
		);
	}
}
