#pragma once

#include <godot_cpp/classes/object.hpp>
#include <godot_cpp/variant/typed_array.hpp>

namespace OpenVic {
	// Land battles for the map and the battle window. Only call these after the gamestate was updated or when the player
	// does something, as they wait for an unfinished day.
	class BattleSingleton : public godot::Object {
		GDCLASS(BattleSingleton, godot::Object)

		static inline BattleSingleton* singleton = nullptr;

	protected:
		static void _bind_methods();

	public:
		// Same order as battle_result_t
		enum BattleResult {
			RESULT_ATTACKER_WON,
			RESULT_DEFENDER_WON,
			RESULT_NO_WINNER
		};

		static BattleSingleton* get_singleton();

		BattleSingleton();
		~BattleSingleton();

		// Every battle in the world: id, position (map coordinates), is_player and progress, which goes from 0 (the attacker
		// loses) to 1 (the attacker wins)
		godot::TypedArray<godot::Dictionary> get_map_battles() const;
		// The player's battles and those which ended in the last days: id, location, and won (or not) if it's over
		godot::TypedArray<godot::Dictionary> get_player_battles(int32_t report_days) const;
		// Everything about a battle or the report of one that is over, empty if there is no such battle any more
		godot::Dictionary get_battle(int64_t battle_id) const;
	};
}

VARIANT_ENUM_CAST(OpenVic::BattleSingleton::BattleResult);
