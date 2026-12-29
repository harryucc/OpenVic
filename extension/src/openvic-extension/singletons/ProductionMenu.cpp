#include <openvic-simulation/core/object/FixedPoint/Math.hpp>
#include <openvic-simulation/economy/BuildingType.hpp>
#include <openvic-simulation/economy/production/FactoryProducer.hpp>
#include <openvic-simulation/economy/production/ProductionType.hpp>
#include <openvic-simulation/map/State.hpp>
#include <openvic-simulation/types/TypedIndices.hpp>

#include <type_safe/strong_typedef.hpp>

#include "openvic-extension/core/Convert.hpp"
#include "openvic-extension/singletons/GameSingleton.hpp"
#include "openvic-extension/singletons/PlayerSingleton.hpp"
#include "openvic-extension/utility/Utilities.hpp"

#include "MenuSingleton.hpp"

using namespace OpenVic;
using namespace godot;

/* PRODUCTION MENU */

static int64_t _get_unemployed_workers(State const& state, BuildingTypeManager const& building_type_manager) {
	// Every type of factory usually wants the same workers, so only count each type of pop once
	memory::vector<pop_type_index_t> counted_types;
	int64_t count = 0;
	for (BuildingType const& building_type : building_type_manager.get_building_types()) {
		if (building_type.production_type == nullptr) {
			continue;
		}
		for (Job const& job : building_type.production_type->get_jobs()) {
			if (std::find(counted_types.begin(), counted_types.end(), job.pop_type_index) == counted_types.end()) {
				counted_types.push_back(job.pop_type_index);
				count += type_safe::get(state.get_unemployed_pops_by_type()[job.pop_type_index]);
			}
		}
	}
	return count;
}

static String _get_cannot_build_reason(State const& state, CountryInstance const& country) {
	if (state.is_colonial_state()) {
		return "FACTORY_COLONIAL_STATE";
	}
	if (!country.get_rule_set().may_build_factory_domestically()) {
		return "FACTORY_PARTY_FORBIDS_BUILDING";
	}
	if (state.get_factories().size() >= State::MAX_FACTORY_COUNT) {
		return "FACTORY_STATE_FULL";
	}
	return {};
}

TypedArray<Dictionary> MenuSingleton::get_production_menu_state_list() const {
	static const StringName province_number_key = "province_number";
	static const StringName name_key = "name";
	static const StringName factory_count_key = "factory_count";
	static const StringName level_count_key = "level_count";
	static const StringName employees_key = "employees";
	static const StringName unemployed_key = "unemployed";
	static const StringName profit_key = "profit";
	static const StringName is_colonial_key = "is_colonial";
	static const StringName is_building_key = "is_building";

	InstanceManager const* instance_manager = GameSingleton::get_singleton()->get_instance_manager();
	ERR_FAIL_NULL_V(instance_manager, {});
	CountryInstance const* country = PlayerSingleton::get_singleton()->get_player_country();
	if (country == nullptr) {
		return {};
	}
	BuildingTypeManager const& building_type_manager =
		instance_manager->definition_manager.get_economy_manager().get_building_type_manager();

	TypedArray<Dictionary> ret;
	for (State const* state : country->get_states()) {
		int64_t level_count = 0, employees = 0;
		fixed_point_t profit = 0;
		bool is_building = false;
		for (memory::unique_ptr<FactoryProducer> const& factory : state->get_factories()) {
			level_count += type_safe::get(factory->building.get_level());
			employees += factory->get_total_employee_count();
			profit += factory->get_average_profit();
			is_building |= factory->building.is_expansion_in_progress();
		}

		Dictionary state_dict;
		state_dict[province_number_key] = static_cast<int64_t>(state->get_capital()->province_definition.get_province_number());
		state_dict[name_key] = Utilities::get_state_name(*this, *state);
		state_dict[factory_count_key] = static_cast<int64_t>(state->get_factories().size());
		state_dict[level_count_key] = level_count;
		state_dict[employees_key] = employees;
		state_dict[unemployed_key] = _get_unemployed_workers(*state, building_type_manager);
		state_dict[profit_key] = static_cast<real_t>(profit);
		state_dict[is_colonial_key] = state->is_colonial_state();
		state_dict[is_building_key] = is_building;
		ret.push_back(state_dict);
	}
	return ret;
}

static TypedArray<Dictionary> _make_goods_array(
	Object const& translation_object, fixed_point_map_t<GoodDefinition const*> const& goods
) {
	static const StringName name_key = "name";
	static const StringName quantity_key = "quantity";

	TypedArray<Dictionary> ret;
	for (auto const& [good, quantity] : goods) {
		Dictionary good_dict;
		good_dict[name_key] = translation_object.tr(convert_to<String>(good->get_identifier()));
		good_dict[quantity_key] = static_cast<real_t>(quantity);
		ret.push_back(good_dict);
	}
	return ret;
}

Dictionary MenuSingleton::get_production_menu_state_info(int32_t province_number) const {
	static const StringName name_key = "name";
	static const StringName factories_key = "factories";
	static const StringName buildable_key = "buildable";
	static const StringName cannot_build_reason_key = "cannot_build_reason";
	static const StringName cash_key = "cash";

	static const StringName type_key = "type";
	static const StringName good_key = "good";
	static const StringName colour_key = "colour";
	static const StringName level_key = "level";
	static const StringName is_built_key = "is_built";
	static const StringName is_closed_key = "is_closed";
	static const StringName is_subsidised_key = "is_subsidised";
	static const StringName priority_key = "priority";
	static const StringName activity_key = "activity";
	static const StringName employees_key = "employees";
	static const StringName max_employees_key = "max_employees";
	static const StringName output_key = "output";
	static const StringName revenue_key = "revenue";
	static const StringName input_costs_key = "input_costs";
	static const StringName wages_key = "wages";
	static const StringName subsidies_key = "subsidies";
	static const StringName average_profit_key = "average_profit";
	static const StringName budget_key = "budget";
	static const StringName input_satisfaction_key = "input_satisfaction";
	static const StringName inputs_key = "inputs";
	static const StringName needed_key = "needed";
	static const StringName stockpile_key = "stockpile";

	static const StringName construction_state_key = "construction_state";
	static const StringName paid_by_capitalists_key = "paid_by_capitalists";
	static const StringName construction_progress_key = "construction_progress";
	static const StringName construction_end_date_key = "construction_end_date";

	static const StringName goods_cost_key = "goods_cost";
	static const StringName money_cost_key = "money_cost";
	static const StringName total_cost_key = "total_cost";
	static const StringName build_days_key = "build_days";
	static const StringName needed_goods_key = "needed_goods";
	static const StringName profit_margin_key = "profit_margin";

	static const StringName can_afford_key = "can_afford";
	static const StringName can_expand_key = "can_expand";
	static const StringName can_open_or_close_key = "can_open_or_close";
	static const StringName can_subsidise_key = "can_subsidise";
	static const StringName can_set_priority_key = "can_set_priority";
	static const StringName can_destroy_key = "can_destroy";

	InstanceManager* instance_manager = GameSingleton::get_singleton()->get_instance_manager();
	ERR_FAIL_NULL_V(instance_manager, {});
	CountryInstance* country = PlayerSingleton::get_singleton()->get_player_country();
	ProvinceInstance const* province =
		instance_manager->get_map_instance().get_province_instance_from_number(province_number);
	if (country == nullptr || province == nullptr || province->get_state() == nullptr) {
		return {};
	}
	State const& state = *province->get_state();
	if (state.get_owner() != country) {
		return {};
	}
	RuleSet const& rule_set = country->get_rule_set();
	MarketInstance const& market_instance = instance_manager->get_market_instance();
	const fixed_point_t cash = country->get_cash_stockpile().load();

	TypedArray<Dictionary> factories;
	for (memory::unique_ptr<FactoryProducer> const& factory : state.get_factories()) {
		BuildingInstance const& building = factory->building;
		BuildingType const& building_type = building.building_type;
		GoodDefinition const& output_good = factory->production_type.output_good;

		Dictionary factory_dict;
		factory_dict[type_key] = static_cast<int64_t>(type_safe::get(building_type.index));
		factory_dict[name_key] = tr(convert_to<String>(building_type.get_identifier()));
		factory_dict[good_key] = tr(convert_to<String>(output_good.get_identifier()));
		factory_dict[colour_key] = convert_to<Color>(output_good.get_colour());
		factory_dict[level_key] = static_cast<int64_t>(type_safe::get(building.get_level()));
		factory_dict[is_built_key] = factory->is_built();
		factory_dict[is_closed_key] = factory->is_closed();
		factory_dict[is_subsidised_key] = factory->is_subsidised();
		factory_dict[priority_key] = static_cast<int64_t>(factory->get_hiring_priority());
		factory_dict[activity_key] = static_cast<real_t>(factory->get_activity());
		factory_dict[employees_key] = factory->get_total_employee_count();
		factory_dict[max_employees_key] = factory->get_max_employee_count();
		factory_dict[output_key] = static_cast<real_t>(factory->get_output_quantity_yesterday());
		factory_dict[revenue_key] = static_cast<real_t>(factory->get_revenue_yesterday());
		factory_dict[input_costs_key] = static_cast<real_t>(factory->get_input_costs_yesterday());
		factory_dict[wages_key] = static_cast<real_t>(factory->get_wages_yesterday());
		factory_dict[subsidies_key] = static_cast<real_t>(factory->get_subsidies_yesterday());
		factory_dict[average_profit_key] = static_cast<real_t>(factory->get_average_profit());
		factory_dict[budget_key] = static_cast<real_t>(factory->get_budget());
		factory_dict[input_satisfaction_key] = static_cast<real_t>(factory->get_input_satisfaction());

		TypedArray<Dictionary> inputs;
		for (FactoryProducer::input_t const& input : factory->get_inputs()) {
			Dictionary input_dict;
			input_dict[name_key] = tr(convert_to<String>(input.good->get_identifier()));
			input_dict[needed_key] = static_cast<real_t>(input.needed_today);
			input_dict[stockpile_key] = static_cast<real_t>(input.stockpile + input.bought);
			inputs.push_back(input_dict);
		}
		factory_dict[inputs_key] = inputs;

		using enum BuildingInstance::ExpansionState;
		factory_dict[construction_state_key] = static_cast<int32_t>(building.get_expansion_state());
		factory_dict[paid_by_capitalists_key] =
			building.is_expansion_in_progress() && building.get_sponsor() == project_sponsor_t::CAPITALISTS;
		factory_dict[construction_progress_key] = static_cast<real_t>(
			building.get_expansion_state() == Preparing
				? building.get_construction_project().get_gathered_proportion()
				: building.get_expansion_progress()
		);
		if (building.get_expansion_state() == Expanding) {
			factory_dict[construction_end_date_key] = Utilities::date_to_formatted_string(building.get_end_date(), false);
		}

		const fixed_point_map_t<GoodDefinition const*> goods_cost = country->get_construction_goods_cost(building_type);
		factory_dict[goods_cost_key] = _make_goods_array(*this, goods_cost);
		factory_dict[total_cost_key] = static_cast<real_t>(country->get_market_value(goods_cost));
		factory_dict[build_days_key] = static_cast<int64_t>(building_type.build_time.to_int());

		factory_dict[can_expand_key] = state.can_expand_factory(building_type, *country);
		factory_dict[can_open_or_close_key] = factory->is_closed()
			? rule_set.may_open_factory_domestically() : rule_set.may_close_factory_domestically();
		factory_dict[can_subsidise_key] = factory->is_subsidised() || rule_set.may_subsidise_factory_domestically();
		factory_dict[can_set_priority_key] = rule_set.may_set_factory_priority_domestically();
		factory_dict[can_destroy_key] = !factory->is_built() || rule_set.may_destroy_factory_domestically();
		factories.push_back(factory_dict);
	}

	TypedArray<Dictionary> buildable;
	for (
		BuildingType const& building_type :
		instance_manager->definition_manager.get_economy_manager().get_building_type_manager().get_building_types()
	) {
		if (!state.can_build_factory(building_type, *country)) {
			continue;
		}
		ProductionType const& production_type = *building_type.production_type;
		GoodDefinition const& output_good = production_type.output_good;
		const fixed_point_map_t<GoodDefinition const*> goods_cost = country->get_construction_goods_cost(building_type);
		const fixed_point_t money_cost = FactoryProducer::calculate_starting_budget(production_type, market_instance);

		Dictionary buildable_dict;
		buildable_dict[type_key] = static_cast<int64_t>(type_safe::get(building_type.index));
		buildable_dict[name_key] = tr(convert_to<String>(building_type.get_identifier()));
		buildable_dict[good_key] = tr(convert_to<String>(output_good.get_identifier()));
		buildable_dict[colour_key] = convert_to<Color>(output_good.get_colour());
		buildable_dict[goods_cost_key] = _make_goods_array(*this, goods_cost);
		buildable_dict[money_cost_key] = static_cast<real_t>(money_cost);
		buildable_dict[total_cost_key] = static_cast<real_t>(country->get_market_value(goods_cost) + money_cost);
		buildable_dict[build_days_key] = static_cast<int64_t>(building_type.build_time.to_int());
		buildable_dict[needed_goods_key] = _make_goods_array(*this, production_type.input_goods);
		buildable_dict[max_employees_key] = static_cast<int64_t>(type_safe::get(production_type.base_workforce_size));
		buildable_dict[profit_margin_key] =
			static_cast<real_t>(FactoryProducer::estimate_profit_margin(production_type, market_instance));
		buildable_dict[can_afford_key] = money_cost <= cash;
		buildable.push_back(buildable_dict);
	}

	Dictionary ret;
	ret[name_key] = Utilities::get_state_name(*this, state);
	ret[factories_key] = factories;
	ret[buildable_key] = buildable;
	ret[cannot_build_reason_key] = _get_cannot_build_reason(state, *country);
	ret[cash_key] = static_cast<real_t>(cash);
	return ret;
}
