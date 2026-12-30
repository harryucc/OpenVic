#include "WarSingleton.hpp"

#include <optional>
#include <string>

#include <godot_cpp/core/error_macros.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>

#include <openvic-simulation/country/CountryInstance.hpp>
#include <openvic-simulation/diplomacy/War.hpp>
#include <openvic-simulation/map/ProvinceInstance.hpp>
#include <openvic-simulation/map/State.hpp>
#include <openvic-simulation/misc/GameAction.hpp>

#include "openvic-extension/core/Bind.hpp"
#include "openvic-extension/core/Convert.hpp"
#include "openvic-extension/singletons/GameSingleton.hpp"
#include "openvic-extension/singletons/PlayerSingleton.hpp"
#include "openvic-extension/utility/Utilities.hpp"

using namespace godot;
using namespace OpenVic;

void WarSingleton::_bind_methods() {
	OV_BIND_METHOD(WarSingleton::get_wars);
	OV_BIND_METHOD(WarSingleton::get_war, { "war_id" });
	OV_BIND_METHOD(WarSingleton::get_war_options, { "country" });
	OV_BIND_METHOD(WarSingleton::get_peace_offers);
	OV_BIND_METHOD(WarSingleton::declare_war, { "country", "demand", "province_number" });
	OV_BIND_METHOD(WarSingleton::add_war_goal, { "war_id", "country", "demand", "province_number" });
	OV_BIND_METHOD(WarSingleton::offer_peace, { "war_id", "country", "terms" });
	OV_BIND_METHOD(WarSingleton::answer_peace_offer, { "war_id", "country", "accept" });
}

WarSingleton* WarSingleton::get_singleton() {
	return singleton;
}

WarSingleton::WarSingleton() {
	ERR_FAIL_COND(singleton != nullptr);
	singleton = this;
}

WarSingleton::~WarSingleton() {
	ERR_FAIL_COND(singleton != this);
	singleton = nullptr;
}

static InstanceManager* get_instance_manager() {
	return GameSingleton::get_singleton()->get_instance_manager();
}

static CountryInstance const* get_player_country() {
	return PlayerSingleton::get_singleton()->get_player_country();
}

static CountryInstance const* find_country(InstanceManager const& instance_manager, String const& identifier) {
	return instance_manager.get_country_instance_manager().get_country_instance_by_identifier(
		convert_to<std::string>(identifier)
	);
}

static War const* find_player_war(InstanceManager& instance_manager, CountryInstance const& player_country, int64_t war_id) {
	War const* war = instance_manager.get_war_manager().get_war(war_id);
	return war != nullptr && war->is_participant(player_country) ? war : nullptr;
}

static String get_war_title(Object const& translation_object, War const& war) {
	return Utilities::get_country_name(translation_object, war.get_attackers().front()) + " - "
		+ Utilities::get_country_name(translation_object, war.get_defenders().front());
}

static StringName get_obstacle_key(war_obstacle_t obstacle) {
	switch (obstacle) {
		using enum war_obstacle_t;
	case NO_SUCH_COUNTRY:     return "WAR_OBSTACLE_NO_SUCH_COUNTRY";
	case ALREADY_AT_WAR:      return "WAR_OBSTACLE_ALREADY_AT_WAR";
	case ALLIED:              return "WAR_OBSTACLE_ALLIED";
	case OVERLORD_OR_SUBJECT: return "WAR_OBSTACLE_OVERLORD_OR_SUBJECT";
	default:                  return {};
	}
}

// The demands which the player could make of a country, as { demand, province, state, infamy, cost }. Those for land also
// have the numbers of all provinces they are about, and a position on the map
static TypedArray<Dictionary> get_demands(
	Object const& translation_object, WarManager const& war_manager, CountryInstance const& player_country,
	CountryInstance const& target
) {
	using enum war_demand_t;

	TypedArray<Dictionary> demands;
	const auto add_demand = [&](war_demand_t demand, State const* state) -> void {
		if (war_manager.get_goal_obstacle(player_country, target, demand, state) != war_obstacle_t::NONE) {
			return;
		}
		Dictionary dict;
		dict["demand"] = static_cast<int32_t>(demand);
		dict["province"] = state != nullptr && state->get_capital() != nullptr
			? static_cast<int32_t>(state->get_capital()->province_definition.get_province_number())
			: 0;
		dict["state"] = state != nullptr ? Utilities::get_state_name(translation_object, *state) : String {};
		dict["infamy"] = static_cast<real_t>(war_manager.get_infamy_cost(player_country, target, demand, state));
		dict["cost"] = static_cast<real_t>(war_manager.get_peace_cost(demand));

		PackedInt32Array provinces;
		if (demand == TAKE_STATE) {
			for (ProvinceInstance const& province : state->get_provinces()) {
				provinces.push_back(province.province_definition.get_province_number());
			}
		} else if (demand == ANNEX) {
			for (ProvinceInstance const* province : target.get_owned_provinces()) {
				provinces.push_back(province->province_definition.get_province_number());
			}
		}
		dict["provinces"] = provinces;
		ProvinceInstance const* centre = state != nullptr ? state->get_capital() : target.get_capital();
		if (centre != nullptr) {
			dict["position"] = GameSingleton::get_singleton()->normalise_map_position(
				centre->province_definition.get_unit_position()
			);
		}
		demands.push_back(dict);
	};
	add_demand(ANNEX, nullptr);
	for (State const* state : target.get_states()) {
		add_demand(TAKE_STATE, state);
	}
	add_demand(HUMILIATE, nullptr);
	return demands;
}

TypedArray<Dictionary> WarSingleton::get_wars() const {
	TypedArray<Dictionary> wars;
	InstanceManager* instance_manager = get_instance_manager();
	CountryInstance const* player_country = get_player_country();
	if (instance_manager == nullptr || player_country == nullptr) {
		return wars;
	}

	for (War const& war : instance_manager->get_war_manager().get_wars()) {
		if (war.is_participant(*player_country)) {
			Dictionary dict;
			dict["id"] = static_cast<int64_t>(war.get_id());
			dict["title"] = get_war_title(*this, war);
			dict["score"] = static_cast<real_t>(war.get_score_for(*player_country));
			wars.push_back(dict);
		}
	}
	return wars;
}

Dictionary WarSingleton::get_war(int64_t war_id) const {
	InstanceManager* instance_manager = get_instance_manager();
	CountryInstance const* player_country = get_player_country();
	if (instance_manager == nullptr || player_country == nullptr) {
		return {};
	}
	War const* war_ptr = find_player_war(*instance_manager, *player_country, war_id);
	if (war_ptr == nullptr) {
		return {};
	}
	War const& war = *war_ptr;
	WarManager const& war_manager = instance_manager->get_war_manager();
	const bool is_leader = war.is_leader(*player_country);

	Dictionary dict;
	dict["id"] = war_id;
	dict["title"] = get_war_title(*this, war);
	dict["score"] = static_cast<real_t>(war.get_score_for(*player_country));
	dict["start_date"] = Utilities::date_to_string(war.get_start_date());
	dict["is_leader"] = is_leader;

	PackedStringArray friends;
	for (CountryInstance const& country : war.get_side_of(*player_country)) {
		friends.push_back(Utilities::get_country_name(*this, country));
	}
	dict["friends"] = friends;

	TypedArray<Dictionary> goals;
	for (WarGoal const& goal : war.get_goals()) {
		CountryInstance const& owner = goal.owner;
		CountryInstance const& target = goal.target;
		Dictionary goal_dict;
		goal_dict["country"] = Utilities::get_country_name(*this, owner);
		goal_dict["target"] = Utilities::get_country_name(*this, target);
		goal_dict["demand"] = static_cast<int32_t>(goal.demand);
		goal_dict["state"] = goal.state != nullptr ? Utilities::get_state_name(*this, *goal.state) : String {};
		goals.push_back(goal_dict);
	}
	dict["goals"] = goals;

	TypedArray<Dictionary> enemies;
	for (CountryInstance const& enemy : war.get_enemies_of(*player_country)) {
		Dictionary enemy_dict;
		enemy_dict["country"] = convert_to<String>(enemy.get_identifier());
		enemy_dict["name"] = Utilities::get_country_name(*this, enemy);
		enemy_dict["is_leader"] = war.is_leader(enemy);
		enemy_dict["is_ai"] = enemy.is_ai();
		enemy_dict["score"] = static_cast<real_t>(war_manager.get_peace_score(war, *player_country, enemy));

		TypedArray<Dictionary> offers;
		for (const peace_terms_t terms : { peace_terms_t::DEMAND, peace_terms_t::WHITE_PEACE, peace_terms_t::CONCEDE }) {
			if (war_manager.can_offer_peace(war, *player_country, enemy, terms)) {
				Dictionary offer;
				offer["terms"] = static_cast<int32_t>(terms);
				offer["cost"] = static_cast<real_t>(war_manager.get_peace_cost(war, *player_country, enemy, terms));
				offer["is_accepted"] = war_manager.would_ai_accept_peace(war, *player_country, enemy, terms);
				offers.push_back(offer);
			}
		}
		enemy_dict["offers"] = offers;
		enemy_dict["demands"] = is_leader
			? get_demands(*this, war_manager, *player_country, enemy)
			: TypedArray<Dictionary> {};
		enemies.push_back(enemy_dict);
	}
	dict["enemies"] = enemies;

	return dict;
}

Dictionary WarSingleton::get_war_options(String const& country) const {
	InstanceManager* instance_manager = get_instance_manager();
	CountryInstance const* player_country = get_player_country();
	if (instance_manager == nullptr || player_country == nullptr) {
		return {};
	}
	CountryInstance const* target = find_country(*instance_manager, country);
	if (target == nullptr) {
		return {};
	}
	WarManager const& war_manager = instance_manager->get_war_manager();

	Dictionary dict;
	dict["country"] = country;
	dict["name"] = Utilities::get_country_name(*this, *target);
	// Prestige can be demanded of every country, so this leaves only the obstacles which are about the countries
	dict["obstacle"] = get_obstacle_key(
		war_manager.get_war_obstacle(*player_country, *target, war_demand_t::HUMILIATE, nullptr)
	);
	const std::optional<Date> truce_end = war_manager.get_truce_end(*player_country, *target);
	dict["truce_end"] = truce_end.has_value() ? Utilities::date_to_string(*truce_end) : String {};
	dict["infamy"] = static_cast<real_t>(player_country->get_infamy_untracked());
	dict["demands"] = get_demands(*this, war_manager, *player_country, *target);

	PackedStringArray target_allies, player_allies;
	for (CountryInstance const& other : instance_manager->get_country_instance_manager().get_country_instances()) {
		if (!other.exists() || !other.is_ai()) {
			continue;
		}
		const bool is_target_ally = other.has_alliance_with(*target);
		const bool is_player_ally = other.has_alliance_with(*player_country);
		if (is_target_ally != is_player_ally) {
			(is_target_ally ? target_allies : player_allies).push_back(Utilities::get_country_name(*this, other));
		}
	}
	dict["target_allies"] = target_allies;
	dict["player_allies"] = player_allies;
	return dict;
}

TypedArray<Dictionary> WarSingleton::get_peace_offers() const {
	TypedArray<Dictionary> offers;
	InstanceManager* instance_manager = get_instance_manager();
	CountryInstance const* player_country = get_player_country();
	if (instance_manager == nullptr || player_country == nullptr) {
		return offers;
	}

	for (PeaceOffer const& offer : instance_manager->get_war_manager().get_peace_offers()) {
		CountryInstance const& sender = offer.sender;
		if (&offer.receiver.get() == player_country) {
			Dictionary dict;
			dict["id"] = static_cast<int64_t>(offer.war_id);
			dict["country"] = convert_to<String>(sender.get_identifier());
			dict["name"] = Utilities::get_country_name(*this, sender);
			dict["terms"] = static_cast<int32_t>(offer.terms);
			dict["expiry_date"] = Utilities::date_to_string(offer.expiry_date);
			offers.push_back(dict);
		}
	}
	return offers;
}

// Province 0, for demands which aren't about a state, becomes any valid province
static province_index_t get_province_index(InstanceManager& instance_manager, int32_t province_number) {
	ProvinceInstance const* province =
		instance_manager.get_map_instance().get_province_instance_from_number(province_number);
	return province != nullptr ? province->index : province_index_t { 0 };
}

void WarSingleton::declare_war(String const& country, int32_t demand, int32_t province_number) const {
	InstanceManager* instance_manager = get_instance_manager();
	CountryInstance const* player_country = get_player_country();
	ERR_FAIL_COND(instance_manager == nullptr || player_country == nullptr);
	CountryInstance const* target = find_country(*instance_manager, country);
	ERR_FAIL_NULL(target);
	instance_manager->queue_game_action<declare_war_argument_t>(
		player_country->index, target->index, static_cast<war_demand_t>(demand),
		get_province_index(*instance_manager, province_number)
	);
}

void WarSingleton::add_war_goal(
	int64_t war_id, String const& country, int32_t demand, int32_t province_number
) const {
	InstanceManager* instance_manager = get_instance_manager();
	CountryInstance const* player_country = get_player_country();
	ERR_FAIL_COND(instance_manager == nullptr || player_country == nullptr);
	CountryInstance const* target = find_country(*instance_manager, country);
	ERR_FAIL_NULL(target);
	instance_manager->queue_game_action<add_war_goal_argument_t>(
		player_country->index, static_cast<unique_id_t>(war_id), target->index, static_cast<war_demand_t>(demand),
		get_province_index(*instance_manager, province_number)
	);
}

void WarSingleton::offer_peace(int64_t war_id, String const& country, int32_t terms) const {
	InstanceManager* instance_manager = get_instance_manager();
	CountryInstance const* player_country = get_player_country();
	ERR_FAIL_COND(instance_manager == nullptr || player_country == nullptr);
	CountryInstance const* receiver = find_country(*instance_manager, country);
	ERR_FAIL_NULL(receiver);
	instance_manager->queue_game_action<offer_peace_argument_t>(
		player_country->index, static_cast<unique_id_t>(war_id), receiver->index, static_cast<peace_terms_t>(terms)
	);
}

void WarSingleton::answer_peace_offer(int64_t war_id, String const& country, bool accept) const {
	InstanceManager* instance_manager = get_instance_manager();
	CountryInstance const* player_country = get_player_country();
	ERR_FAIL_COND(instance_manager == nullptr || player_country == nullptr);
	CountryInstance const* sender = find_country(*instance_manager, country);
	ERR_FAIL_NULL(sender);
	instance_manager->queue_game_action<answer_peace_offer_argument_t>(
		player_country->index, static_cast<unique_id_t>(war_id), sender->index, accept
	);
}
