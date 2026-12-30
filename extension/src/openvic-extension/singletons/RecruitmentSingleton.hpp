#pragma once

#include <godot_cpp/classes/object.hpp>
#include <godot_cpp/variant/typed_array.hpp>

namespace OpenVic {
	struct ProvinceInstance;

	// The regiments and ships which the player can raise and those which are on their way. Unit types are passed as their
	// identifiers. Only call these after the gamestate was updated or when the player does something, as they wait for an
	// unfinished day.
	class RecruitmentSingleton : public godot::Object {
		GDCLASS(RecruitmentSingleton, godot::Object)

		static inline RecruitmentSingleton* singleton = nullptr;

		godot::TypedArray<godot::Dictionary> get_soldiers(ProvinceInstance const& province) const;

	protected:
		static void _bind_methods();

	public:
		static RecruitmentSingleton* get_singleton();

		RecruitmentSingleton();
		~RecruitmentSingleton();

		// The unlocked regiment or ship types with their goods, price at today's market, build days, stats and how many
		// regiments, or in how many ports ships, could be started now
		godot::TypedArray<godot::Dictionary> get_unit_types(bool is_navy) const;
		// Where a type can be raised, with the state and continent. The amount is only for regiments and is 1 for ships.
		godot::TypedArray<godot::Dictionary> get_provinces(bool is_navy, godot::String const& unit_type) const;
		// On their way, in the order in which they were started
		godot::TypedArray<godot::Dictionary> get_recruitments(bool is_navy) const;

		void recruit(bool is_navy, godot::String const& unit_type, int32_t province_number, int32_t amount) const;
		void cancel(int64_t recruitment_id) const;
	};
}
