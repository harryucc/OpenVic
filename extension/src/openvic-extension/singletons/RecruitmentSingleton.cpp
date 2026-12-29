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

	String get_province_name(Object const& translation_object, ProvinceInstance const& province) {
		return translation_object.tr(GUINode::format_province_name(convert_to<String>(province.get_identifier())));
	}
}

TypedArray<Dictionary> RecruitmentSingleton::get_unit_types(bool is_navy) const {
	TypedArray<Dictionary> types;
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
