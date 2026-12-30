#pragma once

#include <godot_cpp/classes/object.hpp>
#include <godot_cpp/variant/typed_array.hpp>

namespace OpenVic {
	// What the player can do to other countries besides war, and the deals they can make. Countries are passed as their
	// identifiers, actions, obstacles and answers as the numbers of diplomatic_action_t, diplomatic_obstacle_t and
	// deal_answer_t. Only call these after the gamestate was updated or when the player does something, as they wait for
	// an unfinished day.
	class DiplomacySingleton : public godot::Object {
		GDCLASS(DiplomacySingleton, godot::Object)

		static inline DiplomacySingleton* singleton = nullptr;

	protected:
		static void _bind_methods();

	public:
		static DiplomacySingleton* get_singleton();

		DiplomacySingleton();
		~DiplomacySingleton();

		// Every action with its costs and what is in the way of it, and how the country stands with the player.
		// Empty if there is no such country.
		godot::Dictionary get_options(godot::String const& country) const;
		void act(godot::String const& country, int32_t action, godot::String const& rival) const;
		void set_influence_priority(godot::String const& country, int32_t priority) const;

		// The states which owner could give to receiver, in the same form as the demands of WarSingleton.
		// names has the names of the state and of all its provinces.
		godot::TypedArray<godot::Dictionary> get_tradable_states(
			godot::String const& owner, godot::String const& receiver
		) const;
		// Both arrays have dictionaries with type (deal_item_type_t), amount and province (its number).
		// Returns answer and missing_money, how much more would make them agree.
		godot::Dictionary evaluate_deal(
			godot::String const& country, godot::TypedArray<godot::Dictionary> const& given,
			godot::TypedArray<godot::Dictionary> const& wanted
		) const;
		void propose_deal(
			godot::String const& country, godot::TypedArray<godot::Dictionary> const& given,
			godot::TypedArray<godot::Dictionary> const& wanted
		) const;
		void repay_loans(godot::String const& country) const;

		// Everyone who looks for a reason for a war and was found out, and the player's own
		godot::TypedArray<godot::Dictionary> get_justifications() const;
		// What stops the player from justifying a war for the demand
		int32_t get_justification_obstacle(godot::String const& country, int32_t demand, int32_t province_number) const;
		int32_t get_justification_days() const;
		void start_justification(godot::String const& country, int32_t demand, int32_t province_number) const;
		void cancel_justification(godot::String const& country) const;
	};
}
