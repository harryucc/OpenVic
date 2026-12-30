#pragma once

#include <godot_cpp/classes/object.hpp>
#include <godot_cpp/variant/packed_int64_array.hpp>
#include <godot_cpp/variant/packed_vector2_array.hpp>

#include <openvic-simulation/military/UnitInstanceGroup.hpp>

namespace OpenVic {
	// What the map and the army panel need to know about armies and navies, and the player's orders to them.
	// Groups and units are passed as their unique ids. Every function waits for an unfinished day, so only call them after
	// the gamestate was updated or when the player does something, not every frame.
	class UnitSingleton : public godot::Object {
		GDCLASS(UnitSingleton, godot::Object)

		static inline UnitSingleton* singleton = nullptr;

		// nullptr if the group doesn't exist or the player can't command it
		static UnitInstanceGroup* get_player_group(int64_t group_id);
		static godot::Vector2 get_map_position(UnitInstanceGroup const& group, ProvinceInstance const& province);

	protected:
		static void _bind_methods();

	public:
		enum MapUnitFlags {
			FLAG_PLAYER = 1,
			FLAG_NAVY = 2,
			FLAG_MOVING = 4
		};

		static UnitSingleton* get_singleton();

		UnitSingleton();
		~UnitSingleton();

		// Every group in the world as arrays with one entry per group: ids, provinces (numbers), positions (map coordinates),
		// colours, unit_counts, organisations (0 to 1) and flags
		godot::Dictionary get_map_units() const;

		// Everything about one of the player's groups, empty if it doesn't exist
		godot::Dictionary get_group(int64_t group_id) const;
		// Map coordinates from where the group is to the end of its path, empty if it isn't moving
		godot::PackedVector2Array get_group_path(int64_t group_id) const;

		// Returns whether at least one group can go there
		bool move_groups(godot::PackedInt64Array const& group_ids, int32_t province_number, bool append) const;
		void stop_groups(godot::PackedInt64Array const& group_ids) const;
		void split_group(int64_t group_id) const;
		// Merges those which are in the same place
		void merge_groups(godot::PackedInt64Array const& group_ids) const;
		// Puts the units, which should be in the same group, into a new one
		void detach_units(godot::PackedInt64Array const& unit_ids) const;
	};
}

VARIANT_ENUM_CAST(OpenVic::UnitSingleton::MapUnitFlags);
