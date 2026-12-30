#pragma once

#include <godot_cpp/classes/object.hpp>

#include <openvic-simulation/core/object/FixedPoint.hpp>
#include <openvic-simulation/population/PopType.hpp>
#include <openvic-simulation/utility/Getters.hpp>

namespace OpenVic {
	struct CountryInstance;
	struct ProvinceInstance;
	struct GUIScrollbar;

	class PlayerSingleton : public godot::Object {
		GDCLASS(PlayerSingleton, godot::Object)

		static inline PlayerSingleton* singleton = nullptr;

		CountryInstance* player_country = nullptr;
		ProvinceInstance const* PROPERTY(selected_province, nullptr);

		static godot::StringName const& _signal_province_selected();

	protected:
		static void _bind_methods();

	public:
		static PlayerSingleton* get_singleton();

		PlayerSingleton();
		~PlayerSingleton();

		void reset_player_singleton();

		// Player country
		// These wait for any background tick, so the country is safe to use until the next frame
		[[nodiscard]] CountryInstance* get_player_country();
		[[nodiscard]] CountryInstance const* get_player_country() const;
		void set_player_country(CountryInstance* new_player_country);
		void set_player_country_by_province_number(int32_t province_number);
		void set_player_country_by_identifier(godot::String const& country_identifier);
		// Empty if there is no player country
		godot::String get_player_country_identifier() const;
		godot::Vector2 get_player_country_capital_position() const;

		// Selected province
		void set_selected_province(ProvinceInstance const* new_selected_province);
		void set_selected_province_by_number(int32_t province_number);
		void unset_selected_province();
		int32_t get_selected_province_number() const;

		// Core
		void toggle_paused() const;
		void increase_speed() const;
		void decrease_speed() const;

		// Production
		void expand_selected_province_building(int32_t building_index) const;
		// These work on the factory of the given type in the state which the province is in
		void build_factory(int32_t province_number, int32_t building_type_index) const;
		void expand_factory(int32_t province_number, int32_t building_type_index) const;
		void destroy_factory(int32_t province_number, int32_t building_type_index) const;
		void set_factory_closed(int32_t province_number, int32_t building_type_index, bool closed) const;
		void set_factory_subsidised(int32_t province_number, int32_t building_type_index, bool subsidised) const;
		void set_factory_priority(int32_t province_number, int32_t building_type_index, int32_t priority) const;

		// Budget
		void set_administration_spending_slider_value(fixed_point_t const value) const;
		void set_education_spending_slider_value(fixed_point_t const value) const;
		void set_military_spending_slider_value(fixed_point_t const value) const;
		void set_social_spending_slider_value(fixed_point_t const value) const;
		void set_national_stockpile_army_spending_slider_value(fixed_point_t const value) const;
		void set_national_stockpile_navy_spending_slider_value(fixed_point_t const value) const;
		void set_national_stockpile_construction_spending_slider_value(fixed_point_t const value) const;
		void set_strata_tax_rate_slider_value(Strata const& strata, fixed_point_t const value) const;
		void set_tariff_rate_slider_value(fixed_point_t const value) const;

		// Technology
		void start_research(godot::String const& technology_identifier) const;

		// Politics

		// Population

		// Trade
		void set_good_automated(int32_t good_index, bool is_automated) const;
		void set_good_trade_order(int32_t good_index, bool is_selling, GUIScrollbar const* amount_slider) const;

		// Diplomacy
		// Changes what the given country thinks of the player's country, and their relation
		void change_relation_of(godot::String const& country_identifier, int32_t change) const;

		// Military
		// Argument true for general, false for admiral
		void create_leader(bool is_general) const;
		void set_can_use_leader(uint64_t leader_id, bool can_use) const;
		// Group id 0 takes the leader away from the army or fleet they lead
		void assign_leader(int64_t leader_id, int64_t group_id) const;
		void set_auto_create_leaders(bool value) const;
		void set_auto_assign_leaders(bool value) const;
		void set_mobilise(bool value) const;
	};
}
