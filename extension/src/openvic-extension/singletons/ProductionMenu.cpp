#include <openvic-simulation/core/object/FixedPoint/Math.hpp>
#include <openvic-simulation/country/CountryInstance.hpp>
#include <openvic-simulation/country/CountryParty.hpp>
#include <openvic-simulation/economy/BuildingType.hpp>
#include <openvic-simulation/economy/production/FactoryProducer.hpp>
#include <openvic-simulation/economy/production/ProductionType.hpp>
#include <openvic-simulation/map/State.hpp>
#include <openvic-simulation/politics/IssueManager.hpp>
#include <openvic-simulation/politics/PartyPolicy.hpp>
#include <openvic-simulation/politics/RuleSet.hpp>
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
	static const StringName industrial_power_key = "industrial_power";
	static const StringName continent_key = "continent";
	static const StringName is_home_continent_key = "is_home_continent";

	InstanceManager const* instance_manager = GameSingleton::get_singleton()->get_instance_manager();
	ERR_FAIL_NULL_V(instance_manager, {});
	CountryInstance const* country = PlayerSingleton::get_singleton()->get_player_country();
	if (country == nullptr) {
		return {};
	}
	BuildingTypeManager const& building_type_manager =
		instance_manager->definition_manager.get_economy_manager().get_building_type_manager();

	const auto get_continent = [](ProvinceInstance const* province) -> Continent const* {
		return province != nullptr ? province->province_definition.get_continent() : nullptr;
	};
	Continent const* const home_continent = get_continent(country->get_capital());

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
		state_dict[industrial_power_key] = static_cast<real_t>(state->get_industrial_power());
		Continent const* const continent = get_continent(state->get_capital());
		state_dict[continent_key] = continent != nullptr ? tr(convert_to<String>(continent->get_identifier())) : String {};
		state_dict[is_home_continent_key] = continent == home_continent;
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

/* Whether the country's rules allow something, and if a party policy decides that, which one the ruling party has
 * and which ones would allow it. */
static Dictionary _make_rule_dict(
	Object const& translation_object, CountryInstance const& country, IssueManager const& issue_manager,
	bool (RuleSet::*rule)() const
) {
	static const StringName allowed_key = "allowed";
	static const StringName policy_key = "policy";
	static const StringName allowing_policies_key = "allowing_policies";

	Dictionary ret;
	ret[allowed_key] = (country.get_rule_set().*rule)();
	CountryParty const* const party = country.get_ruling_party_untracked();
	for (PartyPolicyGroup const& group : issue_manager.get_party_policy_groups()) {
		PackedStringArray allowing_policies;
		for (PartyPolicy const& policy : group.get_party_policies()) {
			if ((policy.rules.*rule)()) {
				allowing_policies.push_back(translation_object.tr(convert_to<String>(policy.get_identifier())));
			}
		}
		if (allowing_policies.is_empty()) {
			continue;
		}
		PartyPolicy const* const party_policy = party != nullptr ? party->get_policies()[group.index] : nullptr;
		ret[policy_key] = party_policy != nullptr
			? translation_object.tr(convert_to<String>(party_policy->get_identifier())) : String {};
		ret[allowing_policies_key] = allowing_policies;
		break;
	}
	return ret;
}

static String _get_cannot_expand_reason(FactoryProducer const& factory, CountryInstance const& country) {
	BuildingInstance const& building = factory.building;
	if (building.is_expansion_in_progress()) {
		return "FACTORY_ALREADY_GROWING";
	}
	if (building.get_level() >= building.building_type.max_level) {
		return "FACTORY_MAX_LEVEL";
	}
	if (!country.get_rule_set().may_expand_factory_domestically()) {
		return "FACTORY_FORBIDDEN";
	}
	if (!country.is_building_type_unlocked(building.building_type)) {
		return "FACTORY_NEEDS_TECHNOLOGY";
	}
	return {};
}

Dictionary MenuSingleton::get_production_menu_state_info(int32_t province_number) const {
	static const StringName name_key = "name";
	static const StringName factories_key = "factories";
	static const StringName buildable_key = "buildable";
	static const StringName cannot_build_reason_key = "cannot_build_reason";
	static const StringName cash_key = "cash";
	static const StringName rules_key = "rules";
	static const StringName industrial_power_key = "industrial_power";
	static const StringName max_industrial_power_key = "max_industrial_power";
	static const StringName worker_count_key = "worker_count";
	static const StringName job_count_key = "job_count";
	static const StringName unemployed_key = "unemployed";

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
	static const StringName cannot_expand_reason_key = "cannot_expand_reason";
	static const StringName jobs_key = "jobs";
	static const StringName count_key = "count";
	static const StringName gathered_goods_key = "gathered_goods";
	static const StringName gathered_key = "gathered";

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
	DefinitionManager const& definition_manager = instance_manager->definition_manager;
	IssueManager const& issue_manager = definition_manager.get_politics_manager().get_issue_manager();
	BuildingTypeManager const& building_type_manager = definition_manager.get_economy_manager().get_building_type_manager();
	PopManager const& pop_manager = definition_manager.get_pop_manager();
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

		factory_dict[cannot_expand_reason_key] = _get_cannot_expand_reason(*factory, *country);

		// What has arrived so far, and what the building site is still waiting for
		if (building.get_expansion_state() == Preparing) {
			ConstructionProject const& project = building.get_construction_project();
			TypedArray<Dictionary> gathered_goods;
			for (auto const& [good, needed] : project.get_goods_needed()) {
				Dictionary good_dict;
				good_dict[name_key] = tr(convert_to<String>(good->get_identifier()));
				good_dict[needed_key] = static_cast<real_t>(needed);
				good_dict[gathered_key] = static_cast<real_t>(needed - project.get_missing_quantity(*good));
				gathered_goods.push_back(good_dict);
			}
			factory_dict[gathered_goods_key] = gathered_goods;
		}

		TypedArray<Dictionary> jobs;
		for (size_t index = 0; index < factory->production_type.get_jobs().size(); ++index) {
			Job const& job = factory->production_type.get_jobs()[index];
			Dictionary job_dict;
			job_dict[name_key] =
				tr(convert_to<String>(pop_manager.get_pop_type_by_index(job.pop_type_index)->get_identifier()));
			job_dict[count_key] = factory->get_employees_per_job()[index];
			jobs.push_back(job_dict);
		}
		factory_dict[jobs_key] = jobs;
		factories.push_back(factory_dict);
	}

	TypedArray<Dictionary> buildable;
	for (BuildingType const& building_type : building_type_manager.get_building_types()) {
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

	Dictionary rules;
	rules["build"] = _make_rule_dict(*this, *country, issue_manager, &RuleSet::may_build_factory_domestically);
	rules["expand"] = _make_rule_dict(*this, *country, issue_manager, &RuleSet::may_expand_factory_domestically);
	rules["open"] = _make_rule_dict(*this, *country, issue_manager, &RuleSet::may_open_factory_domestically);
	rules["close"] = _make_rule_dict(*this, *country, issue_manager, &RuleSet::may_close_factory_domestically);
	rules["subsidise"] = _make_rule_dict(*this, *country, issue_manager, &RuleSet::may_subsidise_factory_domestically);
	rules["set_priority"] =
		_make_rule_dict(*this, *country, issue_manager, &RuleSet::may_set_factory_priority_domestically);
	rules["destroy"] = _make_rule_dict(*this, *country, issue_manager, &RuleSet::may_destroy_factory_domestically);
	rules["capitalists_build"] =
		_make_rule_dict(*this, *country, issue_manager, &RuleSet::pop_may_build_factory_domestically);
	rules["capitalists_expand"] =
		_make_rule_dict(*this, *country, issue_manager, &RuleSet::pop_may_expand_factory_domestically);
	ret[rules_key] = rules;

	// Everything the industrial power of the state depends on, see State::update_gamestate
	int64_t level_count = 0, job_count = 0, worker_count = 0;
	memory::vector<pop_type_index_t> worker_types;
	for (memory::unique_ptr<FactoryProducer> const& factory : state.get_factories()) {
		level_count += type_safe::get(factory->building.get_level());
		job_count += factory->get_max_employee_count();
		for (Job const& job : factory->production_type.get_jobs()) {
			if (std::find(worker_types.begin(), worker_types.end(), job.pop_type_index) == worker_types.end()) {
				worker_types.push_back(job.pop_type_index);
				worker_count += type_safe::get(state.get_population_by_type()[job.pop_type_index]);
			}
		}
	}
	ret[industrial_power_key] = static_cast<real_t>(state.get_industrial_power());
	ret[max_industrial_power_key] = level_count * State::MAX_INDUSTRIAL_POWER_PER_LEVEL;
	ret[worker_count_key] = worker_count;
	ret[job_count_key] = job_count;
	ret[unemployed_key] = _get_unemployed_workers(state, building_type_manager);
	return ret;
}
