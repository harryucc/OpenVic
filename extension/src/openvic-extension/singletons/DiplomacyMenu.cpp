#include <openvic-simulation/ai/AIGoal.hpp>
#include <openvic-simulation/country/CountryInstance.hpp>
#include <openvic-simulation/country/CountryParty.hpp>
#include <openvic-simulation/history/Bookmark.hpp>
#include <openvic-simulation/history/DiplomaticHistory.hpp>
#include <openvic-simulation/map/ProvinceInstance.hpp>
#include <openvic-simulation/population/Culture.hpp>

#include <type_safe/strong_typedef.hpp>

#include "openvic-extension/core/Convert.hpp"
#include "openvic-extension/singletons/GameSingleton.hpp"
#include "openvic-extension/singletons/PlayerSingleton.hpp"
#include "openvic-extension/utility/Utilities.hpp"

#include "MenuSingleton.hpp"

using namespace OpenVic;
using namespace godot;

/* DIPLOMACY MENU */

static StringName get_country_status_localisation_key(const CountryInstance::country_status_t status) {
	switch (status) {
		using enum CountryInstance::country_status_t;
	case COUNTRY_STATUS_GREAT_POWER:         return "DIPLOMACY_MENU_STATUS_GREAT_POWER";
	case COUNTRY_STATUS_SECONDARY_POWER:     return "DIPLOMACY_MENU_STATUS_SECONDARY_POWER";
	case COUNTRY_STATUS_CIVILISED:           return "DIPLOMACY_MENU_STATUS_CIVILISED";
	case COUNTRY_STATUS_PARTIALLY_CIVILISED: return "DIPLOMACY_MENU_STATUS_PARTIALLY_CIVILISED";
	case COUNTRY_STATUS_UNCIVILISED:         return "DIPLOMACY_MENU_STATUS_UNCIVILISED";
	case COUNTRY_STATUS_PRIMITIVE:           return "DIPLOMACY_MENU_STATUS_PRIMITIVE";
	}
	return {};
}

static String get_country_identifier(CountryInstance const& country) {
	return convert_to<String>(country.get_identifier());
}

static Rect2 get_country_flag_rect(CountryInstance& country) {
	GovernmentType const* government_type = country.flag_government_type.get_untracked();
	return GameSingleton::get_singleton()->get_flag_sheet_rect(
		country.index,
		government_type != nullptr ? StringName { convert_to<String>(government_type->get_flag_type()) } : StringName {}
	);
}

/* Alliances and subjects from the history files, as they were at the start of the game. The simulation doesn't copy these
 * into its own country relations yet, and nothing can end them. */
static bool has_starting_alliance(
	InstanceManager const& instance_manager, CountryInstance const& first, CountryInstance const& second
) {
	Bookmark const* bookmark = instance_manager.get_bookmark();
	if (bookmark == nullptr) {
		return false;
	}
	for (AllianceHistory const& alliance :
	     instance_manager.definition_manager.get_history_manager().get_diplomacy_manager().get_alliances(bookmark->date)) {
		if (
			(alliance.first == first.country_definition && alliance.second == second.country_definition)
			|| (alliance.first == second.country_definition && alliance.second == first.country_definition)
		) {
			return true;
		}
	}
	return false;
}

static bool are_allied(InstanceManager const& instance_manager, CountryInstance const& first, CountryInstance const& second) {
	return first.has_alliance_with(second) || has_starting_alliance(instance_manager, first, second);
}

// The country isn't const, as the derived scores are calculated when they are first read
Dictionary MenuSingleton::_make_diplomacy_country_dict(CountryInstance& country) const {
	static const StringName identifier_key = "identifier";
	static const StringName name_key = "name";
	static const StringName continent_key = "continent";
	static const StringName flag_rect_key = "flag_rect";
	static const StringName is_player_key = "is_player";
	static const StringName is_great_power_key = "is_great_power";
	static const StringName prestige_key = "prestige";
	static const StringName industrial_power_key = "industrial_power";
	static const StringName military_power_key = "military_power";
	static const StringName total_score_key = "total_score";
	static const StringName prestige_rank_key = "prestige_rank";
	static const StringName industrial_rank_key = "industrial_rank";
	static const StringName military_rank_key = "military_rank";
	static const StringName total_rank_key = "total_rank";
	static const StringName relation_key = "relation";
	static const StringName opinion_key = "opinion";
	static const StringName opinion_value_key = "opinion_value";
	static const StringName is_neighbour_key = "is_neighbour";
	static const StringName is_in_sphere_key = "is_in_sphere";
	static const StringName is_enemy_key = "is_enemy";
	static const StringName is_ally_key = "is_ally";
	static const StringName enemies_key = "enemies";

	InstanceManager const* instance_manager = GameSingleton::get_singleton()->get_instance_manager();
	ERR_FAIL_NULL_V(instance_manager, {});

	CountryInstance const* player_country = PlayerSingleton::get_singleton()->get_player_country();

	Dictionary dict;
	dict[identifier_key] = get_country_identifier(country);
	dict[name_key] = Utilities::get_country_name(*this, country);
	dict[flag_rect_key] = get_country_flag_rect(country);

	ProvinceInstance const* capital = country.get_capital();
	Continent const* continent = capital != nullptr ? capital->province_definition.get_continent() : nullptr;
	dict[continent_key] = continent != nullptr ? convert_to<String>(continent->get_identifier()) : String {};

	dict[is_great_power_key] = country.is_great_power();
	dict[prestige_key] = static_cast<real_t>(country.get_prestige_untracked());
	dict[industrial_power_key] = static_cast<real_t>(country.get_industrial_power_untracked());
	dict[military_power_key] = static_cast<real_t>(country.military_power.get_untracked());
	dict[total_score_key] = static_cast<real_t>(country.total_score.get_untracked());
	dict[prestige_rank_key] = static_cast<uint64_t>(country.get_prestige_rank());
	dict[industrial_rank_key] = static_cast<uint64_t>(country.get_industrial_rank());
	dict[military_rank_key] = static_cast<uint64_t>(country.get_military_rank());
	dict[total_rank_key] = static_cast<uint64_t>(country.get_total_rank());

	PackedStringArray enemies;
	for (CountryInstance const& enemy : country.get_war_enemies()) {
		enemies.push_back(get_country_identifier(enemy));
	}
	dict[enemies_key] = enemies;

	const bool is_player = &country == player_country;
	dict[is_player_key] = is_player;

	if (player_country != nullptr && !is_player) {
		const CountryRelationManager::OpinionType opinion = country.get_opinion_of(*player_country);
		dict[relation_key] = static_cast<int32_t>(player_country->get_relations_with(country));
		dict[opinion_key] = convert_to<String>(CountryRelationManager::get_opinion_identifier(opinion));
		dict[opinion_value_key] = static_cast<int32_t>(opinion);
		dict[is_neighbour_key] = player_country->is_neighbour(country);
		dict[is_in_sphere_key] = country.get_sphere_owner_untracked() == player_country;
		dict[is_enemy_key] = player_country->is_at_war_with(country);
		dict[is_ally_key] = are_allied(*instance_manager, *player_country, country);
	}

	return dict;
}

TypedArray<Dictionary> MenuSingleton::get_diplomacy_menu_country_list() const {
	InstanceManager* instance_manager = GameSingleton::get_singleton()->get_instance_manager();
	ERR_FAIL_NULL_V(instance_manager, {});

	TypedArray<Dictionary> ret;
	for (CountryInstance& country : instance_manager->get_country_instance_manager().get_country_instances()) {
		if (country.exists() && !country.is_rebel_country()) {
			ret.push_back(_make_diplomacy_country_dict(country));
		}
	}
	return ret;
}

Dictionary MenuSingleton::get_diplomacy_menu_country_info(String const& country_identifier) const {
	static const StringName status_key = "status";
	static const StringName government_key = "government";
	static const StringName party_key = "party";
	static const StringName party_colour_key = "party_colour";
	static const StringName tech_school_key = "tech_school";
	static const StringName population_key = "population";
	static const StringName primary_culture_key = "primary_culture";
	static const StringName accepted_cultures_key = "accepted_cultures";
	static const StringName allies_key = "allies";
	static const StringName overlords_key = "overlords";
	static const StringName subjects_key = "subjects";
	static const StringName is_ai_key = "is_ai";
	static const StringName goal_key = "goal";
	static const StringName personality_key = "personality";
	static const StringName ambition_key = "ambition";
	static const StringName militarism_key = "militarism";
	static const StringName curiosity_key = "curiosity";
	static const StringName compassion_key = "compassion";
	static const StringName thrift_key = "thrift";

	InstanceManager const* instance_manager = GameSingleton::get_singleton()->get_instance_manager();
	ERR_FAIL_NULL_V(instance_manager, {});

	CountryInstanceManager const& country_instance_manager = instance_manager->get_country_instance_manager();
	CountryInstance const* country_ptr =
		country_instance_manager.get_country_instance_by_identifier(convert_to<std::string>(country_identifier));
	ERR_FAIL_NULL_V(country_ptr, {});
	CountryInstance const& country = *country_ptr;

	Dictionary ret;

	ret[status_key] = get_country_status_localisation_key(country.get_country_status());

	if (GovernmentType const* government_type = country.get_government_type_untracked()) {
		ret[government_key] = convert_to<String>(government_type->get_identifier());
	}
	if (CountryParty const* party = country.get_ruling_party_untracked()) {
		ret[party_key] = convert_to<String>(party->get_identifier());
		ret[party_colour_key] = convert_to<Color>(party->get_colour());
	}
	if (TechnologySchool const* tech_school = country.get_tech_school_untracked()) {
		ret[tech_school_key] = convert_to<String>(tech_school->get_identifier());
	}

	ret[population_key] = static_cast<int64_t>(type_safe::get(country.get_total_population()));

	if (Culture const* primary_culture = country.get_primary_culture()) {
		ret[primary_culture_key] = convert_to<String>(primary_culture->get_identifier());
	}
	PackedStringArray accepted_cultures;
	for (Culture const* culture : country.get_accepted_cultures()) {
		accepted_cultures.push_back(convert_to<String>(culture->get_identifier()));
	}
	ret[accepted_cultures_key] = accepted_cultures;

	PackedStringArray allies, overlords, subjects;
	for (CountryInstance const& other : country_instance_manager.get_country_instances()) {
		if (&other == &country || !other.exists()) {
			continue;
		}
		if (are_allied(*instance_manager, country, other)) {
			allies.push_back(get_country_identifier(other));
		}
	}
	if (Bookmark const* bookmark = instance_manager->get_bookmark()) {
		for (SubjectHistory const& subject_history :
		     instance_manager->definition_manager.get_history_manager().get_diplomacy_manager().get_subjects(bookmark->date)) {
			const bool is_overlord = subject_history.overlord == country.country_definition;
			if (!is_overlord && subject_history.subject != country.country_definition) {
				continue;
			}
			CountryInstance const& other = country_instance_manager.get_country_instance_by_definition(
				is_overlord ? subject_history.subject : subject_history.overlord
			);
			if (other.exists()) {
				(is_overlord ? subjects : overlords).push_back(get_country_identifier(other));
			}
		}
	}
	ret[allies_key] = allies;
	ret[overlords_key] = overlords;
	ret[subjects_key] = subjects;

	ret[is_ai_key] = country.is_ai();
	CountryAIState const& ai_state = country.get_ai_state();
	ret[goal_key] = convert_to<String>(get_ai_goal_identifier(ai_state.goal));

	Dictionary personality;
	personality[ambition_key] = static_cast<real_t>(ai_state.personality.ambition);
	personality[militarism_key] = static_cast<real_t>(ai_state.personality.militarism);
	personality[curiosity_key] = static_cast<real_t>(ai_state.personality.curiosity);
	personality[compassion_key] = static_cast<real_t>(ai_state.personality.compassion);
	personality[thrift_key] = static_cast<real_t>(ai_state.personality.thrift);
	ret[personality_key] = personality;

	return ret;
}
