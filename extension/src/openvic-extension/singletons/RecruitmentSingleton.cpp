#include "RecruitmentSingleton.hpp"

#include <algorithm>
#include <string>
#include <vector>

#include <godot_cpp/core/error_macros.hpp>

#include <openvic-simulation/country/CountryInstance.hpp>
#include <openvic-simulation/map/ProvinceInstance.hpp>
#include <openvic-simulation/map/State.hpp>
#include <openvic-simulation/military/UnitRecruitment.hpp>
#include <openvic-simulation/misc/GameAction.hpp>

#include "openvic-extension/classes/GUINode.hpp"
#include "openvic-extension/core/Bind.hpp"
#include "openvic-extension/core/Convert.hpp"
#include "openvic-extension/singletons/GameSingleton.hpp"
#include "openvic-extension/singletons/PlayerSingleton.hpp"
#include "openvic-extension/utility/Utilities.hpp"

using namespace godot;
using namespace OpenVic;

void RecruitmentSingleton::_bind_methods() {
	OV_BIND_METHOD(RecruitmentSingleton::get_unit_types, { "is_navy" });
	OV_BIND_METHOD(RecruitmentSingleton::get_provinces, { "is_navy", "unit_type" });
	OV_BIND_METHOD(RecruitmentSingleton::get_recruitments, { "is_navy" });
	OV_BIND_METHOD(RecruitmentSingleton::recruit, { "is_navy", "unit_type", "province_number", "amount" });
	OV_BIND_METHOD(RecruitmentSingleton::cancel, { "recruitment_id" });
}

RecruitmentSingleton* RecruitmentSingleton::get_singleton() {
	return singleton;
}

RecruitmentSingleton::RecruitmentSingleton() {
	ERR_FAIL_COND(singleton != nullptr);
	singleton = this;
}

RecruitmentSingleton::~RecruitmentSingleton() {
	ERR_FAIL_COND(singleton != this);
	singleton = nullptr;
}

namespace {
	// Calls function with the player's country and all unit types of the branch
	template<typename Function>
	void with_unit_types(bool is_navy, Function&& function) {
		InstanceManager* instance_manager = GameSingleton::get_singleton()->get_instance_manager();
		CountryInstance const* player_country = PlayerSingleton::get_singleton()->get_player_country();
		if (instance_manager == nullptr || player_country == nullptr) {
			return;
		}
		CountryInstance& country =
			instance_manager->get_country_instance_manager().get_country_instance_by_index(player_country->index);
		UnitTypeManager const& unit_type_manager =
			GameSingleton::get_singleton()->get_definition_manager().get_military_manager().get_unit_type_manager();
		if (is_navy) {
			function(*instance_manager, country, unit_type_manager.get_ship_types());
		} else {
			function(*instance_manager, country, unit_type_manager.get_regiment_types());
		}
	}

	// How many could be started in the province now
	int64_t get_amount(
		RecruitmentManager const& manager, CountryInstance const& country, RegimentType const& type,
		ProvinceInstance const& province
	) {
		return manager.get_obstacle(country, type, province) == recruitment_obstacle_t::NONE
			? RecruitmentManager::get_available_regiments(country, type, province)
			: 0;
	}
	int64_t get_amount(
		RecruitmentManager const& manager, CountryInstance const& country, ShipType const& type,
		ProvinceInstance const& province
	) {
		return manager.get_obstacle(country, type, province) == recruitment_obstacle_t::NONE ? 1 : 0;
	}

	// { key: String, value: float } for the numbers of a type, with what technology adds to them
	void add_stat(TypedArray<Dictionary>& stats, char const* key, fixed_point_t value) {
		Dictionary stat;
		stat["key"] = key;
		stat["value"] = static_cast<real_t>(value);
		stats.push_back(stat);
	}
	TypedArray<Dictionary> get_stats(
		ModifierEffectCache const& cache, CountryInstance const& country, RegimentType const& type
	) {
		using effects_t = ModifierEffectCache::regiment_type_effects_t;
		effects_t const& base = cache.get_army_base_effects();
		effects_t const& special = cache.get_regiment_type_effects(type);
		const auto bonus = [&](auto effect) -> fixed_point_t {
			return country.get_modifier_effect_value(*effect(base)) + country.get_modifier_effect_value(*effect(special));
		};
		TypedArray<Dictionary> stats;
		add_stat(stats, "ATTACK", type.attack + bonus([](effects_t const& effects) { return effects.get_attack(); }));
		add_stat(stats, "DEFENCE", type.defence + bonus([](effects_t const& effects) { return effects.get_defence(); }));
		add_stat(stats, "SUPPORT", type.support + bonus([](effects_t const& effects) { return effects.get_support(); }));
		add_stat(
			stats, "DISCIPLINE", type.discipline + bonus([](effects_t const& effects) { return effects.get_discipline(); })
		);
		add_stat(stats, "MANEUVER", type.maneuver + bonus([](effects_t const& effects) { return effects.get_maneuver(); }));
		return stats;
	}
	TypedArray<Dictionary> get_stats(ModifierEffectCache const& cache, CountryInstance const& country, ShipType const& type) {
		using effects_t = ModifierEffectCache::ship_type_effects_t;
		effects_t const& base = cache.get_navy_base_effects();
		effects_t const& special = cache.get_ship_type_effects(type);
		const auto bonus = [&](auto effect) -> fixed_point_t {
			return country.get_modifier_effect_value(*effect(base)) + country.get_modifier_effect_value(*effect(special));
		};
		TypedArray<Dictionary> stats;
		add_stat(stats, "HULL", type.hull + bonus([](effects_t const& effects) { return effects.get_hull(); }));
		add_stat(stats, "GUNS", type.gun_power + bonus([](effects_t const& effects) { return effects.get_gun_power(); }));
		add_stat(stats, "RANGE", type.fire_range + bonus([](effects_t const& effects) { return effects.get_fire_range(); }));
		add_stat(stats, "EVASION", type.evasion + bonus([](effects_t const& effects) { return effects.get_evasion(); }));
		add_stat(
			stats, "TORPEDOES",
			type.torpedo_attack + bonus([](effects_t const& effects) { return effects.get_torpedo_attack(); })
		);
		add_stat(stats, "PORT_LEVEL", fixed_point_t(static_cast<int32_t>(type.min_port_level)));
		return stats;
	}

	// Icons of our own are picked by this
	char const* get_category(UnitType::unit_category_t category) {
		using enum UnitType::unit_category_t;
		switch (category) {
		case INFANTRY: return "infantry";
		case CAVALRY: return "cavalry";
		case SUPPORT: return "support";
		case SPECIAL: return "special";
		case BIG_SHIP: return "big_ship";
		case LIGHT_SHIP: return "light_ship";
		case TRANSPORT: return "transport";
		default: return "";
		}
	}

	String get_province_name(Object const& translation_object, ProvinceInstance const& province) {
		return translation_object.tr(GUINode::format_province_name(convert_to<String>(province.get_identifier())));
	}
}

// The province's soldiers, each { culture: String, size: int, brigades: int, max_brigades: int }
TypedArray<Dictionary> RecruitmentSingleton::get_soldiers(ProvinceInstance const& province) const {
	TypedArray<Dictionary> soldiers;
	for (Pop const& pop : province.get_pops()) {
		if (pop.get_type().can_be_recruited) {
			Dictionary dict;
			dict["culture"] = tr(convert_to<String>(pop.culture.get_identifier()));
			dict["size"] = static_cast<int64_t>(type_safe::get(pop.get_size()));
			dict["brigades"] = static_cast<int64_t>(pop.get_regiment_count());
			dict["max_brigades"] = static_cast<int64_t>(pop.get_max_supported_regiments());
			soldiers.push_back(dict);
		}
	}
	return soldiers;
}

TypedArray<Dictionary> RecruitmentSingleton::get_unit_types(bool is_navy) const {
	TypedArray<Dictionary> types;
	ModifierEffectCache const& modifier_effect_cache =
		GameSingleton::get_singleton()->get_definition_manager().get_modifier_manager().get_modifier_effect_cache();
	with_unit_types(is_navy, [&](InstanceManager& instance_manager, CountryInstance& country, auto const& unit_types) -> void {
		RecruitmentManager const& manager = instance_manager.get_recruitment_manager();
		for (auto const& type : unit_types) {
			if (!country.is_unit_type_unlocked(type)) {
				continue;
			}
			int64_t amount = 0;
			for (ProvinceInstance const* province : country.get_owned_provinces()) {
				amount += get_amount(manager, country, type, *province);
			}

			const auto goods_cost = country.get_unit_goods_cost(type);
			String goods;
			for (auto const& [good, quantity] : goods_cost) {
				if (!goods.is_empty()) {
					goods += ", ";
				}
				goods += Utilities::fixed_point_to_string_dp(quantity, 1) + " " + tr(convert_to<String>(good->get_identifier()));
			}

			Dictionary dict;
			dict["type"] = convert_to<String>(type.get_identifier());
			dict["name"] = tr(convert_to<String>(type.get_identifier()));
			dict["goods"] = goods;
			dict["price"] = static_cast<real_t>(country.get_market_value(goods_cost));
			TypedArray<Dictionary> stats = get_stats(modifier_effect_cache, country, type);
			add_stat(stats, "SPEED", type.maximum_speed);
			add_stat(stats, "SUPPLIES", type.supply_consumption);
			dict["stats"] = stats;
			dict["category"] = get_category(type.unit_category);
			dict["days"] = static_cast<int64_t>(RecruitmentManager::get_build_time(country, type).to_int());
			dict["amount"] = amount;
			types.push_back(dict);
		}
	});
	return types;
}

TypedArray<Dictionary> RecruitmentSingleton::get_provinces(bool is_navy, String const& unit_type) const {
	const std::string identifier = convert_to<std::string>(unit_type);
	TypedArray<Dictionary> provinces;
	with_unit_types(is_navy, [&](InstanceManager& instance_manager, CountryInstance& country, auto const& unit_types) -> void {
		RecruitmentManager const& manager = instance_manager.get_recruitment_manager();
		for (auto const& type : unit_types) {
			if (type.get_identifier() != identifier) {
				continue;
			}
			for (ProvinceInstance const* province : country.get_owned_provinces()) {
				const int64_t amount = get_amount(manager, country, type, *province);
				if (amount > 0) {
					Dictionary dict;
					dict["province"] = static_cast<int32_t>(province->province_definition.get_province_number());
					dict["name"] = get_province_name(*this, *province);
					dict["state"] = province->get_state() != nullptr
						? Utilities::get_state_name(*this, *province->get_state()) : String {};
					Continent const* const continent = province->province_definition.get_continent();
					dict["continent"] = continent != nullptr ? tr(convert_to<String>(continent->get_identifier())) : String {};
					if (!is_navy) {
						dict["soldiers"] = get_soldiers(*province);
					}
					dict["amount"] = amount;
					provinces.push_back(dict);
				}
			}
		}
	});
	return provinces;
}

TypedArray<Dictionary> RecruitmentSingleton::get_recruitments(bool is_navy) const {
	TypedArray<Dictionary> dicts;
	InstanceManager* instance_manager = GameSingleton::get_singleton()->get_instance_manager();
	CountryInstance const* player_country = PlayerSingleton::get_singleton()->get_player_country();
	if (instance_manager == nullptr || player_country == nullptr) {
		return dicts;
	}

	std::vector<UnitRecruitment const*> recruitments;
	for (UnitRecruitment const& recruitment : instance_manager->get_recruitment_manager().get_recruitments()) {
		if (
			&recruitment.country == player_country
			&& (recruitment.unit_type.branch == unit_branch_t::NAVAL) == is_navy
		) {
			recruitments.push_back(&recruitment);
		}
	}
	// New ones can take the place of older ones which are finished
	std::sort(recruitments.begin(), recruitments.end(), [](UnitRecruitment const* left, UnitRecruitment const* right) -> bool {
		return left->unique_id < right->unique_id;
	});

	for (UnitRecruitment const* recruitment : recruitments) {
		Dictionary dict;
		dict["id"] = static_cast<int64_t>(recruitment->unique_id);
		dict["name"] = tr(convert_to<String>(recruitment->unit_type.get_identifier()));
		dict["location"] = get_province_name(*this, recruitment->province);
		dict["progress"] = static_cast<real_t>(recruitment->get_progress(instance_manager->get_today()));
		dict["end_date"] = recruitment->get_end_date().has_value()
			? Utilities::date_to_string(*recruitment->get_end_date()) : String {};
		dicts.push_back(dict);
	}
	return dicts;
}

void RecruitmentSingleton::recruit(
	bool is_navy, String const& unit_type, int32_t province_number, int32_t amount
) const {
	InstanceManager* instance_manager = GameSingleton::get_singleton()->get_instance_manager();
	CountryInstance const* player_country = PlayerSingleton::get_singleton()->get_player_country();
	ERR_FAIL_COND(instance_manager == nullptr || player_country == nullptr);
	ProvinceInstance const* province =
		instance_manager->get_map_instance().get_province_instance_from_number(province_number);
	ERR_FAIL_NULL(province);
	UnitTypeManager const& unit_type_manager =
		GameSingleton::get_singleton()->get_definition_manager().get_military_manager().get_unit_type_manager();
	const std::string identifier = convert_to<std::string>(unit_type);

	if (is_navy) {
		ShipType const* type = unit_type_manager.get_ship_type_by_identifier(identifier);
		ERR_FAIL_NULL(type);
		for (int32_t count = 0; count < amount; ++count) {
			instance_manager->queue_game_action<start_ship_construction_argument_t>(
				player_country->index, type->index, province->index
			);
		}
	} else {
		RegimentType const* type = unit_type_manager.get_regiment_type_by_identifier(identifier);
		ERR_FAIL_NULL(type);
		for (int32_t count = 0; count < amount; ++count) {
			instance_manager->queue_game_action<start_land_unit_recruitment_argument_t>(
				player_country->index, type->index, province->index, pop_id_in_province_t { 0 }
			);
		}
	}
}

void RecruitmentSingleton::cancel(int64_t recruitment_id) const {
	InstanceManager* instance_manager = GameSingleton::get_singleton()->get_instance_manager();
	CountryInstance const* player_country = PlayerSingleton::get_singleton()->get_player_country();
	ERR_FAIL_COND(instance_manager == nullptr || player_country == nullptr);
	instance_manager->queue_game_action<cancel_unit_recruitment_argument_t>(
		player_country->index, static_cast<unique_id_t>(recruitment_id)
	);
}
