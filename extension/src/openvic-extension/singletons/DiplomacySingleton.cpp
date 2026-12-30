#include "DiplomacySingleton.hpp"

#include <string>

#include <godot_cpp/core/error_macros.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/packed_string_array.hpp>

#include <openvic-simulation/country/CountryInstance.hpp>
#include <openvic-simulation/diplomacy/DiplomacyManager.hpp>
#include <openvic-simulation/diplomacy/War.hpp>
#include <openvic-simulation/map/ProvinceInstance.hpp>
#include <openvic-simulation/map/State.hpp>
#include <openvic-simulation/misc/GameAction.hpp>

#include "openvic-extension/classes/GUINode.hpp"
#include "openvic-extension/core/Bind.hpp"
#include "openvic-extension/core/Convert.hpp"
#include "openvic-extension/singletons/GameSingleton.hpp"
#include "openvic-extension/singletons/PlayerSingleton.hpp"
#include "openvic-extension/utility/Utilities.hpp"

using namespace godot;
using namespace OpenVic;

void DiplomacySingleton::_bind_methods() {
	OV_BIND_METHOD(DiplomacySingleton::get_options, { "country" });
	OV_BIND_METHOD(DiplomacySingleton::act, { "country", "action", "rival" });
	OV_BIND_METHOD(DiplomacySingleton::set_influence_priority, { "country", "priority" });
	OV_BIND_METHOD(DiplomacySingleton::get_tradable_states, { "owner", "receiver" });
	OV_BIND_METHOD(DiplomacySingleton::evaluate_deal, { "country", "given", "wanted" });
	OV_BIND_METHOD(DiplomacySingleton::propose_deal, { "country", "given", "wanted" });
	OV_BIND_METHOD(DiplomacySingleton::repay_loans, { "country" });
	OV_BIND_METHOD(DiplomacySingleton::get_justifications);
	OV_BIND_METHOD(DiplomacySingleton::get_justification_obstacle, { "country", "demand", "province_number" });
	OV_BIND_METHOD(DiplomacySingleton::get_justification_days);
	OV_BIND_METHOD(DiplomacySingleton::start_justification, { "country", "demand", "province_number" });
	OV_BIND_METHOD(DiplomacySingleton::cancel_justification, { "country" });
}

DiplomacySingleton* DiplomacySingleton::get_singleton() {
	return singleton;
}

DiplomacySingleton::DiplomacySingleton() {
	ERR_FAIL_COND(singleton != nullptr);
	singleton = this;
}

DiplomacySingleton::~DiplomacySingleton() {
	ERR_FAIL_COND(singleton != this);
	singleton = nullptr;
}

namespace {
	// The player and one other country, unset if either is missing
	struct pair_t {
		InstanceManager* instance_manager = nullptr;
		CountryInstance const* player = nullptr;
		CountryInstance const* other = nullptr;

		explicit pair_t(String const& identifier) {
			InstanceManager* const manager = GameSingleton::get_singleton()->get_instance_manager();
			if (manager == nullptr) {
				return;
			}
			player = PlayerSingleton::get_singleton()->get_player_country();
			other = manager->get_country_instance_manager().get_country_instance_by_identifier(
				convert_to<std::string>(identifier)
			);
			if (player != nullptr && other != nullptr) {
				instance_manager = manager;
			}
		}

		explicit operator bool() const {
			return instance_manager != nullptr;
		}
	};
}

static String get_identifier(CountryInstance const& country) {
	return convert_to<String>(country.get_identifier());
}

// Province 0, for demands which aren't about a state, becomes any valid province
static province_index_t get_province_index(InstanceManager& instance_manager, int32_t province_number) {
	ProvinceInstance const* province =
		instance_manager.get_map_instance().get_province_instance_from_number(province_number);
	return province != nullptr ? province->index : province_index_t { 0 };
}

static State const* get_state(InstanceManager& instance_manager, int32_t province_number) {
	ProvinceInstance const* province =
		instance_manager.get_map_instance().get_province_instance_from_number(province_number);
	return province != nullptr ? province->get_state() : nullptr;
}

// False if there are too many items
static bool read_items(
	InstanceManager& instance_manager, TypedArray<Dictionary> const& from, deal_t::items_t& items
) {
	if (from.size() > static_cast<int64_t>(items.size())) {
		return false;
	}
	for (int64_t index = 0; index < from.size(); ++index) {
		const Dictionary dict = from[index];
		deal_item_t& item = items[index];
		item.type = static_cast<deal_item_type_t>(static_cast<int32_t>(dict.get("type", 0)));
		item.amount = static_cast<int32_t>(dict.get("amount", 0));
		if (item.type == deal_item_type_t::STATE) {
			item.province = get_province_index(instance_manager, dict.get("province", 0));
		}
	}
	return true;
}

Dictionary DiplomacySingleton::get_options(String const& country) const {
	const pair_t pair { country };
	if (!pair) {
		return {};
	}
	CountryInstance const& player = *pair.player;
	CountryInstance const& other = *pair.other;
	DiplomacyManager const& diplomacy = pair.instance_manager->get_diplomacy_manager();

	Dictionary dict;
	dict["points"] = static_cast<real_t>(player.get_diplomatic_points());
	dict["cash"] = static_cast<real_t>(player.get_cash_stockpile().load());
	dict["is_great_power"] = player.is_great_power();
	dict["is_target_great_power"] = other.is_great_power();
	dict["influence"] = static_cast<real_t>(player.get_influence_with(other));
	dict["influence_gain"] = static_cast<real_t>(diplomacy.get_influence_gain(player, other));
	dict["priority"] = static_cast<int32_t>(player.get_influence_priority_with(other));
	dict["has_access"] = player.has_military_access_to(other);
	dict["gives_access"] = other.has_military_access_to(player);
	CountryInstance const* const sphere_owner = other.get_sphere_owner_untracked();
	dict["sphere_owner"] = sphere_owner != nullptr ? Utilities::get_country_name(*this, *sphere_owner) : String {};
	dict["daily_subsidy"] = static_cast<real_t>(diplomacy.get_daily_war_subsidy(player));

	fixed_point_t owed_to_them = 0, owed_by_them = 0;
	for (Loan const& loan : diplomacy.get_loans()) {
		if (loan.borrower.get() == player && loan.lender.get() == other) {
			owed_to_them += loan.remaining;
		} else if (loan.borrower.get() == other && loan.lender.get() == player) {
			owed_by_them += loan.remaining;
		}
	}
	dict["owed_to_them"] = static_cast<real_t>(owed_to_them);
	dict["owed_by_them"] = static_cast<real_t>(owed_by_them);

	TypedArray<Dictionary> actions;
	for (size_t index = 0; index < DIPLOMATIC_ACTION_COUNT; ++index) {
		const diplomatic_action_t action = static_cast<diplomatic_action_t>(index);
		Dictionary action_dict;
		action_dict["points"] = static_cast<real_t>(diplomacy.get_diplomatic_points_cost(action));
		action_dict["influence"] = static_cast<real_t>(diplomacy.get_influence_cost(action));
		if (!needs_rival(action)) {
			action_dict["obstacle"] = static_cast<int32_t>(diplomacy.get_obstacle(action, player, other, nullptr));
			actions.push_back(action_dict);
			continue;
		}

		// Possible if it is against at least one of the other great powers
		TypedArray<Dictionary> rivals;
		diplomatic_obstacle_t obstacle = diplomatic_obstacle_t::NO_SUCH_COUNTRY;
		for (CountryInstance const& rival :
		     pair.instance_manager->get_country_instance_manager().get_country_instances()) {
			if (!rival.is_great_power() || &rival == &player || &rival == &other) {
				continue;
			}
			const diplomatic_obstacle_t rival_obstacle = diplomacy.get_obstacle(action, player, other, &rival);
			if (rival_obstacle == diplomatic_obstacle_t::NONE || obstacle != diplomatic_obstacle_t::NONE) {
				obstacle = rival_obstacle;
			}
			Dictionary rival_dict;
			rival_dict["country"] = get_identifier(rival);
			rival_dict["name"] = Utilities::get_country_name(*this, rival);
			rival_dict["influence"] = static_cast<real_t>(rival.get_influence_with(other));
			rival_dict["opinion"] =
				convert_to<String>(CountryRelationManager::get_opinion_identifier(other.get_opinion_of(rival)));
			rival_dict["obstacle"] = static_cast<int32_t>(rival_obstacle);
			rivals.push_back(rival_dict);
		}
		action_dict["rivals"] = rivals;
		action_dict["obstacle"] = static_cast<int32_t>(obstacle);
		actions.push_back(action_dict);
	}
	dict["actions"] = actions;
	return dict;
}

void DiplomacySingleton::act(String const& country, int32_t action, String const& rival) const {
	const pair_t pair { country };
	ERR_FAIL_COND(!pair);
	ERR_FAIL_INDEX(action, static_cast<int32_t>(DIPLOMATIC_ACTION_COUNT));
	const diplomatic_action_t diplomatic_action = static_cast<diplomatic_action_t>(action);
	country_index_t rival_index = pair.player->index;
	if (needs_rival(diplomatic_action)) {
		const pair_t rival_pair { rival };
		ERR_FAIL_COND(!rival_pair);
		rival_index = rival_pair.other->index;
	}
	pair.instance_manager->queue_game_action<diplomatic_action_argument_t>(
		pair.player->index, pair.other->index, diplomatic_action, rival_index
	);
}

void DiplomacySingleton::set_influence_priority(String const& country, int32_t priority) const {
	const pair_t pair { country };
	ERR_FAIL_COND(!pair);
	ERR_FAIL_INDEX(priority, DiplomacyManager::MAX_INFLUENCE_PRIORITY + 1);
	pair.instance_manager->queue_game_action<set_influence_priority_argument_t>(
		pair.player->index, pair.other->index, static_cast<uint8_t>(priority)
	);
}

TypedArray<Dictionary> DiplomacySingleton::get_tradable_states(String const& owner, String const& receiver) const {
	TypedArray<Dictionary> states;
	const pair_t owner_pair { owner };
	const pair_t receiver_pair { receiver };
	if (!owner_pair || !receiver_pair) {
		return states;
	}
	WarManager const& war_manager = owner_pair.instance_manager->get_war_manager();
	for (State const* state : owner_pair.other->get_states()) {
		if (state->get_capital() == nullptr
			|| war_manager.get_demand_obstacle(*receiver_pair.other, *owner_pair.other, war_demand_t::TAKE_STATE, state)
				!= war_obstacle_t::NONE) {
			continue;
		}
		Dictionary dict;
		const String state_name = Utilities::get_state_name(*this, *state);
		PackedStringArray names;
		names.push_back(state_name);
		PackedInt32Array provinces;
		for (ProvinceInstance const& province : state->get_provinces()) {
			provinces.push_back(province.province_definition.get_province_number());
			names.push_back(tr(GUINode::format_province_name(convert_to<String>(province.get_identifier()))));
		}
		dict["province"] = static_cast<int32_t>(state->get_capital()->province_definition.get_province_number());
		dict["state"] = state_name;
		dict["names"] = names;
		dict["provinces"] = provinces;
		dict["position"] = GameSingleton::get_singleton()->normalise_map_position(
			state->get_capital()->province_definition.get_unit_position()
		);
		states.push_back(dict);
	}
	return states;
}

Dictionary DiplomacySingleton::evaluate_deal(
	String const& country, TypedArray<Dictionary> const& given, TypedArray<Dictionary> const& wanted
) const {
	Dictionary dict;
	dict["answer"] = static_cast<int32_t>(deal_answer_t::INVALID);
	dict["missing_money"] = 0;
	const pair_t pair { country };
	deal_t deal;
	if (!pair || !read_items(*pair.instance_manager, given, deal.given)
		|| !read_items(*pair.instance_manager, wanted, deal.wanted)) {
		return dict;
	}
	const deal_evaluation_t evaluation =
		pair.instance_manager->get_diplomacy_manager().evaluate_deal(*pair.player, *pair.other, deal);
	dict["answer"] = static_cast<int32_t>(evaluation.answer);
	// One more, as the amounts in deals are whole numbers
	dict["missing_money"] = evaluation.missing_money > 0
		? static_cast<int64_t>(evaluation.missing_money.truncate<int64_t>()) + 1
		: static_cast<int64_t>(0);
	return dict;
}

void DiplomacySingleton::propose_deal(
	String const& country, TypedArray<Dictionary> const& given, TypedArray<Dictionary> const& wanted
) const {
	const pair_t pair { country };
	ERR_FAIL_COND(!pair);
	deal_t deal;
	ERR_FAIL_COND(!read_items(*pair.instance_manager, given, deal.given));
	ERR_FAIL_COND(!read_items(*pair.instance_manager, wanted, deal.wanted));
	pair.instance_manager->queue_game_action<propose_deal_argument_t>(pair.player->index, pair.other->index, deal);
}

void DiplomacySingleton::repay_loans(String const& country) const {
	const pair_t pair { country };
	ERR_FAIL_COND(!pair);
	pair.instance_manager->queue_game_action<repay_loans_argument_t>(pair.player->index, pair.other->index);
}

TypedArray<Dictionary> DiplomacySingleton::get_justifications() const {
	TypedArray<Dictionary> justifications;
	InstanceManager const* instance_manager = GameSingleton::get_singleton()->get_instance_manager();
	if (instance_manager == nullptr) {
		return justifications;
	}
	CountryInstance const* player_country = PlayerSingleton::get_singleton()->get_player_country();
	for (WarJustification const& justification : instance_manager->get_diplomacy_manager().get_justifications()) {
		CountryInstance const& owner = justification.owner;
		const bool is_own = &owner == player_country;
		if (!is_own && !justification.is_discovered) {
			continue;
		}
		CountryInstance const& target = justification.target;
		Dictionary dict;
		dict["country"] = get_identifier(owner);
		dict["name"] = Utilities::get_country_name(*this, owner);
		dict["target"] = get_identifier(target);
		dict["target_name"] = Utilities::get_country_name(*this, target);
		dict["is_own"] = is_own;
		dict["is_discovered"] = justification.is_discovered;
		dict["is_ready"] = justification.is_ready(instance_manager->get_today());
		dict["demand"] = static_cast<int32_t>(justification.demand);
		dict["state"] = justification.state != nullptr
			? Utilities::get_state_name(*this, *justification.state)
			: String {};
		dict["ready_date"] = Utilities::date_to_string(justification.ready_date);
		dict["end_date"] = Utilities::date_to_string(justification.ready_date + WarJustification::VALID_DAYS);
		justifications.push_back(dict);
	}
	return justifications;
}

int32_t DiplomacySingleton::get_justification_obstacle(
	String const& country, int32_t demand, int32_t province_number
) const {
	const pair_t pair { country };
	if (!pair) {
		return static_cast<int32_t>(diplomatic_obstacle_t::NO_SUCH_COUNTRY);
	}
	const war_demand_t war_demand = static_cast<war_demand_t>(demand);
	return static_cast<int32_t>(pair.instance_manager->get_diplomacy_manager().get_justification_obstacle(
		*pair.player, *pair.other, war_demand,
		war_demand == war_demand_t::TAKE_STATE ? get_state(*pair.instance_manager, province_number) : nullptr
	));
}

int32_t DiplomacySingleton::get_justification_days() const {
	InstanceManager const* instance_manager = GameSingleton::get_singleton()->get_instance_manager();
	return instance_manager != nullptr ? instance_manager->get_diplomacy_manager().get_justification_days() : 0;
}

void DiplomacySingleton::start_justification(String const& country, int32_t demand, int32_t province_number) const {
	const pair_t pair { country };
	ERR_FAIL_COND(!pair);
	pair.instance_manager->queue_game_action<start_justification_argument_t>(
		pair.player->index, pair.other->index, static_cast<war_demand_t>(demand),
		get_province_index(*pair.instance_manager, province_number)
	);
}

void DiplomacySingleton::cancel_justification(String const& country) const {
	const pair_t pair { country };
	ERR_FAIL_COND(!pair);
	pair.instance_manager->queue_game_action<cancel_justification_argument_t>(pair.player->index, pair.other->index);
}
