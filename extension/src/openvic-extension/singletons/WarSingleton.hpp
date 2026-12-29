#pragma once

#include <godot_cpp/classes/object.hpp>
#include <godot_cpp/variant/typed_array.hpp>

namespace OpenVic {
	// The player's wars, and orders to declare war and make peace. Countries are passed as their identifiers, demands and
	// terms as the numbers of war_demand_t and peace_terms_t. Only call these after the gamestate was updated or when the
	// player does something, as they wait for an unfinished day.
	class WarSingleton : public godot::Object {
		GDCLASS(WarSingleton, godot::Object)

		static inline WarSingleton* singleton = nullptr;

	protected:
		static void _bind_methods();

	public:
		static WarSingleton* get_singleton();

		WarSingleton();
		~WarSingleton();

		// Id, title and score of each war
		godot::TypedArray<godot::Dictionary> get_wars() const;
		// Everything about one of the player's wars, empty if it's over
		godot::Dictionary get_war(int64_t war_id) const;
		// Whether the player can declare war on a country, what they could demand and who would help it
		godot::Dictionary get_war_options(godot::String const& country) const;
		// Those which wait for the player's answer
		godot::TypedArray<godot::Dictionary> get_peace_offers() const;

		void declare_war(godot::String const& country, int32_t demand, int32_t province_number) const;
		void add_war_goal(
			int64_t war_id, godot::String const& country, int32_t demand, int32_t province_number
		) const;
		void offer_peace(int64_t war_id, godot::String const& country, int32_t terms) const;
		void answer_peace_offer(int64_t war_id, godot::String const& country, bool accept) const;
	};
}
