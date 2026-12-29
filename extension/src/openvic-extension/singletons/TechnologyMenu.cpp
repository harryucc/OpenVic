#include <algorithm>
#include <optional>

#include <openvic-simulation/country/CountryInstance.hpp>
#include <openvic-simulation/economy/BuildingType.hpp>
#include <openvic-simulation/military/UnitType.hpp>
#include <openvic-simulation/research/Invention.hpp>
#include <openvic-simulation/research/InventionDiscovery.hpp>
#include <openvic-simulation/research/Technology.hpp>
#include <openvic-simulation/scripts/ConditionEvaluator.hpp>

#include "openvic-extension/core/Convert.hpp"
#include "openvic-extension/singletons/GameSingleton.hpp"
#include "openvic-extension/singletons/PlayerSingleton.hpp"
#include "openvic-extension/utility/Utilities.hpp"

#include "MenuSingleton.hpp"

using namespace OpenVic;
using namespace godot;

/* TECHNOLOGY MENU */

// Matches the State enum in TechnologyMenu.gd
enum struct technology_state_t : int32_t {
	RESEARCHED,
	RESEARCHING,
	AVAILABLE,
	TOO_EARLY,
	NEEDS_PREVIOUS,
	UNCIVILISED
};

static technology_state_t get_technology_state(CountryInstance const& country, Technology const& technology, const Date today) {
	using enum technology_state_t;
	if (country.is_technology_unlocked(technology)) {
		return RESEARCHED;
	}
	if (country.get_current_research_untracked() == &technology) {
		return RESEARCHING;
	}
	if (country.can_research_tech(technology, today)) {
		return AVAILABLE;
	}
	if (!country.is_civilised()) {
		return UNCIVILISED;
	}
	const size_t index_in_area = technology.index_in_area;
	return index_in_area > 0 && !country.is_technology_unlocked(technology.area.get_technologies()[index_in_area - 1])
		? NEEDS_PREVIOUS
		: TOO_EARLY;
}

static TechnologyManager const& get_technology_manager() {
	return GameSingleton::get_singleton()->get_definition_manager().get_research_manager().get_technology_manager();
}

TypedArray<Dictionary> MenuSingleton::get_technology_menu_tree() const {
	static const StringName identifier_key = "identifier";
	static const StringName name_key = "name";
	static const StringName areas_key = "areas";
	static const StringName technologies_key = "technologies";
	static const StringName year_key = "year";

	TypedArray<Dictionary> folders;
	for (TechnologyFolder const& folder : get_technology_manager().get_technology_folders()) {
		TypedArray<Dictionary> areas;
		for (TechnologyArea const& area : folder.get_technology_areas()) {
			TypedArray<Dictionary> technologies;
			for (Technology const& technology : area.get_technologies()) {
				const String identifier = convert_to<String>(technology.get_identifier());
				Dictionary technology_dict;
				technology_dict[identifier_key] = identifier;
				technology_dict[name_key] = tr(identifier);
				technology_dict[year_key] = static_cast<int32_t>(technology.year);
				technologies.push_back(technology_dict);
			}
			Dictionary area_dict;
			area_dict[name_key] = tr(convert_to<String>(area.get_identifier()));
			area_dict[technologies_key] = technologies;
			areas.push_back(area_dict);
		}
		const String identifier = convert_to<String>(folder.get_identifier());
		Dictionary folder_dict;
		folder_dict[identifier_key] = identifier;
		folder_dict[name_key] = tr(identifier);
		folder_dict[areas_key] = areas;
		folders.push_back(folder_dict);
	}
	return folders;
}

Dictionary MenuSingleton::get_technology_menu_info() const {
	static const StringName states_key = "states";
	static const StringName school_key = "school";
	static const StringName school_effects_key = "school_effects";
	static const StringName daily_points_key = "daily_points";
	static const StringName stored_points_key = "stored_points";
	static const StringName current_key = "current";
	static const StringName invested_key = "invested";
	static const StringName cost_key = "cost";
	static const StringName completion_date_key = "completion_date";
	static const StringName possible_inventions_key = "possible_inventions";
	static const StringName discoveries_key = "discoveries";
	static const StringName name_key = "name";
	static const StringName chance_key = "chance";
	static const StringName effects_key = "effects";
	static const StringName date_key = "date";

	InstanceManager* instance_manager = GameSingleton::get_singleton()->get_instance_manager();
	CountryInstance* country = PlayerSingleton::get_singleton()->get_player_country();
	if (instance_manager == nullptr || country == nullptr) {
		return {};
	}
	const Date today = instance_manager->get_today();

	Dictionary ret;

	Dictionary states;
	for (Technology const& technology : get_technology_manager().get_technologies()) {
		states[convert_to<String>(technology.get_identifier())] =
			static_cast<int32_t>(get_technology_state(*country, technology, today));
	}
	ret[states_key] = states;

	if (TechnologySchool const* school = country->get_tech_school_untracked()) {
		ret[school_key] = tr(convert_to<String>(school->get_identifier()));
		ret[school_effects_key] = _make_modifier_effects_tooltip(*school).strip_edges();
	}

	ret[daily_points_key] = static_cast<real_t>(country->get_daily_research_points_untracked());
	ret[stored_points_key] = static_cast<real_t>(country->get_research_point_stockpile_untracked());

	if (Technology const* current = country->get_current_research_untracked()) {
		ret[current_key] = convert_to<String>(current->get_identifier());
		ret[invested_key] = static_cast<real_t>(country->get_invested_research_points_untracked());
		ret[cost_key] = static_cast<real_t>(country->get_current_research_cost_untracked());
		ret[completion_date_key] =
			Utilities::date_to_formatted_string(country->get_expected_research_completion_date_untracked(), false);
	}

	const ConditionEvaluator evaluator { *instance_manager, condition_scope_t::from_country(*country) };
	TypedArray<Dictionary> possible_inventions;
	for (Invention const& invention :
	     instance_manager->definition_manager.get_research_manager().get_invention_manager().get_inventions()) {
		if (country->is_invention_unlocked(invention)) {
			continue;
		}
		const invention_status_t status = calculate_invention_status(evaluator, invention);
		if (!status.is_possible) {
			continue;
		}
		Dictionary invention_dict;
		invention_dict[name_key] = tr(convert_to<String>(invention.get_identifier()));
		invention_dict[chance_key] = static_cast<real_t>(status.monthly_chance);
		invention_dict[effects_key] = _make_modifier_effects_tooltip(invention).strip_edges();
		possible_inventions.push_back(invention_dict);
	}
	ret[possible_inventions_key] = possible_inventions;

	// Newest first
	TypedArray<Dictionary> discoveries;
	const auto invention_discoveries = country->get_invention_discoveries();
	for (auto it = invention_discoveries.rbegin(); it != invention_discoveries.rend(); ++it) {
		Invention const& invention = it->first.get();
		Dictionary discovery_dict;
		discovery_dict[name_key] = tr(convert_to<String>(invention.get_identifier()));
		discovery_dict[date_key] = Utilities::date_to_formatted_string(it->second, false);
		discovery_dict[effects_key] = _make_modifier_effects_tooltip(invention).strip_edges();
		discoveries.push_back(discovery_dict);
	}
	ret[discoveries_key] = discoveries;

	return ret;
}

Dictionary MenuSingleton::get_technology_menu_technology_info(String const& technology_identifier) const {
	static const StringName cost_key = "cost";
	static const StringName base_cost_key = "base_cost";
	static const StringName days_key = "days";
	static const StringName effects_key = "effects";
	static const StringName units_key = "units";
	static const StringName buildings_key = "buildings";
	static const StringName inventions_key = "inventions";
	static const StringName name_key = "name";
	static const StringName is_discovered_key = "is_discovered";
	static const StringName is_possible_key = "is_possible";
	static const StringName chance_key = "chance";
	static const StringName unlocks_gas_attack_key = "unlocks_gas_attack";
	static const StringName unlocks_gas_defence_key = "unlocks_gas_defence";

	InstanceManager* instance_manager = GameSingleton::get_singleton()->get_instance_manager();
	CountryInstance* country = PlayerSingleton::get_singleton()->get_player_country();
	if (instance_manager == nullptr || country == nullptr) {
		return {};
	}
	Technology const* technology =
		get_technology_manager().get_technology_by_identifier(convert_to<std::string>(technology_identifier));
	ERR_FAIL_NULL_V(technology, {});

	const auto get_unit_names = [this](auto const& units) -> PackedStringArray {
		PackedStringArray names;
		for (UnitType const* unit : units) {
			names.push_back(tr(convert_to<String>(unit->get_identifier())));
		}
		return names;
	};
	const auto get_building_names = [this](auto const& buildings) -> PackedStringArray {
		PackedStringArray names;
		for (BuildingType const* building : buildings) {
			names.push_back(tr(convert_to<String>(building->get_identifier())));
		}
		return names;
	};

	Dictionary ret;

	const fixed_point_t cost = country->calculate_research_cost(*technology);
	ret[cost_key] = static_cast<real_t>(cost);
	ret[base_cost_key] = static_cast<real_t>(technology->cost);

	// Stored points are used up first, no value means it would never be finished
	const fixed_point_t missing_points =
		std::max(cost - country->get_research_point_stockpile_untracked(), fixed_point_t::_0);
	const fixed_point_t daily_points = country->get_daily_research_points_untracked();
	if (missing_points <= 0) {
		ret[days_key] = 1;
	} else if (daily_points > 0) {
		ret[days_key] = (missing_points / daily_points).ceil<int64_t>();
	}

	ret[effects_key] = _make_modifier_effects_tooltip(*technology).strip_edges();
	ret[units_key] = get_unit_names(technology->activated_units);
	ret[buildings_key] = get_building_names(technology->activated_buildings);

	const ConditionEvaluator evaluator { *instance_manager, condition_scope_t::from_country(*country) };
	TypedArray<Dictionary> inventions;
	for (Invention const& invention : technology->get_inventions()) {
		const invention_status_t status = calculate_invention_status(evaluator, invention);
		Dictionary invention_dict;
		invention_dict[name_key] = tr(convert_to<String>(invention.get_identifier()));
		invention_dict[is_discovered_key] = country->is_invention_unlocked(invention);
		invention_dict[is_possible_key] = status.is_possible;
		invention_dict[chance_key] = static_cast<real_t>(status.monthly_chance);
		invention_dict[effects_key] = _make_modifier_effects_tooltip(invention).strip_edges();
		invention_dict[units_key] = get_unit_names(invention.activated_units);
		invention_dict[buildings_key] = get_building_names(invention.activated_buildings);
		invention_dict[unlocks_gas_attack_key] = invention.unlocks_gas_attack;
		invention_dict[unlocks_gas_defence_key] = invention.unlocks_gas_defence;
		inventions.push_back(invention_dict);
	}
	ret[inventions_key] = inventions;

	return ret;
}
