#include <algorithm>
#include <string>

#include <openvic-simulation/core/object/FixedPoint/Math.hpp>
#include <openvic-simulation/country/CountryInstance.hpp>
#include <openvic-simulation/country/CountryInstanceManager.hpp>
#include <openvic-simulation/defines/CountryDefines.hpp>
#include <openvic-simulation/economy/BuildingType.hpp>
#include <openvic-simulation/economy/GoodDefinition.hpp>
#include <openvic-simulation/economy/production/FactoryProducer.hpp>
#include <openvic-simulation/economy/production/ProductionType.hpp>
#include <openvic-simulation/map/ProvinceInstance.hpp>
#include <openvic-simulation/map/State.hpp>
#include <openvic-simulation/modifier/ModifierEffectCache.hpp>
#include <openvic-simulation/population/Pop.hpp>
#include <openvic-simulation/population/PopType.hpp>
#include <openvic-simulation/types/TypedIndices.hpp>

#include <type_safe/strong_typedef.hpp>

#include "openvic-extension/core/Convert.hpp"
#include "openvic-extension/singletons/GameSingleton.hpp"
#include "openvic-extension/singletons/PlayerSingleton.hpp"
#include "openvic-extension/utility/Utilities.hpp"

#include "MenuSingleton.hpp"

using namespace OpenVic;
using namespace godot;

/* PROVINCE WINDOW */

/* How well the state is administered, from 0 to 1. The same rule as for a whole country, see
 * CountryInstance::update_gamestate, but with the people of the state only. */
static fixed_point_t _get_administrative_efficiency(
	State const& state, CountryInstance& owner, ModifierEffectCache const& modifier_effect_cache, pop_sum_t administrators
) {
	const pop_sum_t desired_administrators =
		fp::multiply_truncate(state.get_total_population(), owner.desired_administrator_percentage.get_untracked());
	if (desired_administrators <= 0) {
		return fixed_point_t::_1;
	}
	const pop_sum_t effective_administrators = fp::multiply_truncate(
		administrators,
		fixed_point_t::_1 + owner.get_modifier_effect_value(*modifier_effect_cache.get_administrative_efficiency())
	);
	return std::clamp(
		fp::from_fraction(effective_administrators, desired_administrators) * (
			fixed_point_t::_1 + owner.get_modifier_effect_value(*modifier_effect_cache.get_administrative_efficiency_modifier())
		),
		fixed_point_t::_0, fixed_point_t::_1
	);
}

/* The weight of soldiers which the province can feed for the given country. Rule and numbers from
 * https://github.com/schombert/Project-Alice/blob/main/docs/rules.md, "Supply limit". */
static fixed_point_t _get_supply_limit(
	ProvinceInstance const& province, CountryInstance const& country, ModifierEffectCache const& modifier_effect_cache
) {
	CountryInstance const* controller = province.get_controller();
	fixed_point_t factor = 1;
	if (controller == &country) {
		factor = province.get_owner() == &country ? fixed_point_t { 5 } / 2 : fixed_point_t { 2 };
	} else if (
		(controller != nullptr && (country.has_alliance_with(*controller) || country.has_military_access_to(*controller)))
		|| std::any_of(
			province.get_cores().begin(), province.get_cores().end(),
			[&country](CountryInstance const* core) -> bool { return core == &country; }
		)
	) {
		factor = 2;
	}
	return std::max(
		(province.get_modifier_effect_value(*modifier_effect_cache.get_supply_limit_local_base()) + 1) * factor *
			(country.get_modifier_effect_value(*modifier_effect_cache.get_supply_limit_global_percentage_change()) + 1),
		fixed_point_t::_0
	);
}

Dictionary MenuSingleton::get_province_window_info(int32_t province_number) const {
	static const StringName is_own_key = "is_own";
	static const StringName is_colonial_key = "is_colonial";
	static const StringName owner_key = "owner";
	static const StringName controller_key = "controller";
	static const StringName siege_progress_key = "siege_progress";
	static const StringName sphere_owner_key = "sphere_owner";
	static const StringName owner_info_key = "owner_info";
	static const StringName relations_key = "relations";
	static const StringName allies_key = "allies";
	static const StringName overlords_key = "overlords";
	static const StringName subjects_key = "subjects";
	static const StringName enemies_key = "enemies";
	static const StringName cores_key = "cores";
	static const StringName state_population_key = "state_population";
	static const StringName administrators_key = "administrators";
	static const StringName administrative_efficiency_key = "administrative_efficiency";
	static const StringName rgo_owner_type_key = "rgo_owner_type";
	static const StringName rgo_owner_count_key = "rgo_owner_count";
	static const StringName crime_fighting_key = "crime_fighting";
	static const StringName good_key = "good";
	static const StringName good_colour_key = "good_colour";
	static const StringName literacy_key = "literacy";
	static const StringName militancy_key = "militancy";
	static const StringName consciousness_key = "consciousness";
	static const StringName growth_key = "growth";
	static const StringName migration_key = "migration";
	static const StringName supply_limit_key = "supply_limit";
	static const StringName regiment_count_key = "regiment_count";
	static const StringName max_regiment_count_key = "max_regiment_count";
	static const StringName units_present_key = "units_present";
	static const StringName has_port_key = "has_port";
	static const StringName factories_key = "factories";
	static const StringName name_key = "name";
	static const StringName level_key = "level";
	static const StringName employees_key = "employees";
	static const StringName max_employees_key = "max_employees";
	static const StringName is_built_key = "is_built";

	GameSingleton* game_singleton = GameSingleton::get_singleton();
	InstanceManager* instance_manager = game_singleton->get_instance_manager();
	ERR_FAIL_NULL_V(instance_manager, {});
	CountryInstance* player_country = PlayerSingleton::get_singleton()->get_player_country();
	ProvinceInstance const* province_ptr =
		instance_manager->get_map_instance().get_province_instance_from_number(province_number);
	if (province_ptr == nullptr) {
		return {};
	}
	ProvinceInstance const& province = *province_ptr;
	DefinitionManager const& definition_manager = game_singleton->get_definition_manager();
	ModifierEffectCache const& modifier_effect_cache =
		definition_manager.get_modifier_manager().get_modifier_effect_cache();

	/* Provinces only give read access to their countries, and the scores need more. */
	const auto make_country_dict = [this, instance_manager](CountryInstance const& country) -> Dictionary {
		CountryInstance* mutable_country =
			instance_manager->get_country_instance_manager().get_country_instance_by_identifier(country.get_identifier());
		return mutable_country != nullptr ? _make_diplomacy_country_dict(*mutable_country) : Dictionary {};
	};

	const auto make_country_dicts =
		[this, instance_manager](PackedStringArray const& identifiers) -> TypedArray<Dictionary> {
			TypedArray<Dictionary> dicts;
			for (String const& identifier : identifiers) {
				CountryInstance* country = instance_manager->get_country_instance_manager().get_country_instance_by_identifier(
					convert_to<std::string>(identifier)
				);
				if (country != nullptr) {
					dicts.push_back(_make_diplomacy_country_dict(*country));
				}
			}
			return dicts;
		};

	Dictionary ret;
	CountryInstance const* owner = province.get_owner();
	ret[is_own_key] = owner != nullptr && owner == player_country;
	ret[is_colonial_key] = province.is_colonial_province();
	if (owner != nullptr) {
		const Dictionary owner_dict = make_country_dict(*owner);
		ret[owner_key] = owner_dict;
		const Dictionary owner_info = get_diplomacy_menu_country_info(convert_to<String>(owner->get_identifier()));
		ret[owner_info_key] = owner_info;
		Dictionary relations;
		for (StringName const& relation_key : { allies_key, overlords_key, subjects_key }) {
			relations[relation_key] = make_country_dicts(owner_info[relation_key]);
		}
		relations[enemies_key] = make_country_dicts(owner_dict[enemies_key]);
		ret[relations_key] = relations;
		if (CountryInstance const* sphere_owner = owner->get_sphere_owner_untracked()) {
			ret[sphere_owner_key] = make_country_dict(*sphere_owner);
		}
	}
	if (province.is_occupied() && province.get_controller() != nullptr) {
		ret[controller_key] = make_country_dict(*province.get_controller());
	}
	ret[siege_progress_key] = static_cast<real_t>(province.get_siege_progress());

	TypedArray<Dictionary> cores;
	for (CountryInstance const* core : province.get_cores()) {
		cores.push_back(make_country_dict(*core));
	}
	ret[cores_key] = cores;

	if (GoodDefinition const* good = province.get_rgo_good()) {
		ret[good_key] = convert_to<String>(good->get_identifier());
		ret[good_colour_key] = convert_to<Color>(good->get_colour());
	}

	State const* state = province.get_state();
	if (state != nullptr) {
		ret[state_population_key] = static_cast<int64_t>(type_safe::get(state->get_total_population()));

		pop_sum_t administrators = 0;
		pop_type_index_t pop_type_index {};
		for (const pop_sum_t size : state->get_population_by_type()) {
			if (game_singleton->get_pop_type(pop_type_index).is_administrator) {
				administrators += size;
			}
			++pop_type_index;
		}
		ret[administrators_key] = static_cast<int64_t>(type_safe::get(administrators));

		CountryInstance* state_owner = state->get_owner();
		if (state_owner != nullptr) {
			const fixed_point_t efficiency =
				_get_administrative_efficiency(*state, *state_owner, modifier_effect_cache, administrators);
			ret[administrative_efficiency_key] = static_cast<real_t>(efficiency);

			CountryDefines const& defines = definition_manager.get_define_manager().get_country_defines();
			ret[crime_fighting_key] = static_cast<real_t>(
				(
					efficiency * defines.get_admin_efficiency_crimefight_percent()
					+ state_owner->get_administration_spending_slider_value().get_value_untracked()
						* defines.get_admin_spending_crimefight_percent()
				) * (defines.get_max_crimefight_percent() - defines.get_min_crimefight_percent())
				+ defines.get_min_crimefight_percent()
			);
		}

		ProductionType const* production_type = province.get_rgo().get_production_type_nullable();
		if (production_type != nullptr && production_type->owner.has_value()) {
			const pop_type_index_t owner_type_index = production_type->owner->pop_type_index;
			ret[rgo_owner_type_key] =
				tr(convert_to<String>(game_singleton->get_pop_type(owner_type_index).get_identifier()));
			ret[rgo_owner_count_key] =
				static_cast<int64_t>(type_safe::get(state->get_population_by_type()[owner_type_index]));
		}

		TypedArray<Dictionary> factories;
		for (memory::unique_ptr<FactoryProducer> const& factory : state->get_factories()) {
			Dictionary factory_dict;
			factory_dict[name_key] = tr(convert_to<String>(factory->building.building_type.get_identifier()));
			factory_dict[level_key] = static_cast<int64_t>(type_safe::get(factory->building.get_level()));
			factory_dict[employees_key] = factory->get_total_employee_count();
			factory_dict[max_employees_key] = factory->get_max_employee_count();
			factory_dict[is_built_key] = factory->is_built();
			factories.push_back(factory_dict);
		}
		ret[factories_key] = factories;
	}

	ret[literacy_key] = static_cast<real_t>(province.get_average_literacy());
	ret[militancy_key] = static_cast<real_t>(province.get_average_militancy());
	ret[consciousness_key] = static_cast<real_t>(province.get_average_consciousness());

	int64_t growth = 0, migration = 0, regiment_count = 0, max_regiment_count = 0;
	for (Pop const& pop : province.get_pops()) {
		growth += type_safe::get(pop.get_num_grown());
		migration += type_safe::get(pop.get_num_migrated_internal()) + type_safe::get(pop.get_num_migrated_external())
			+ type_safe::get(pop.get_num_migrated_colonial());
		regiment_count += pop.get_regiment_count();
		max_regiment_count += pop.get_max_supported_regiments();
	}
	ret[growth_key] = growth;
	ret[migration_key] = migration;
	ret[regiment_count_key] = regiment_count;
	ret[max_regiment_count_key] = max_regiment_count;
	ret[units_present_key] = static_cast<int64_t>(province.get_land_regiment_count());
	ret[has_port_key] = province.province_definition.has_port();

	if (player_country != nullptr) {
		ret[supply_limit_key] = static_cast<real_t>(_get_supply_limit(province, *player_country, modifier_effect_cache));
	}
	return ret;
}
