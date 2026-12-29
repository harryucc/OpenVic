#pragma once

#include <functional>
#include <span>
#include <vector>

#include <godot_cpp/classes/object.hpp>

#include <openvic-simulation/interface/GFXObject.hpp>
#include <openvic-simulation/military/UnitInstanceGroup.hpp>
#include <openvic-simulation/types/OrderedContainers.hpp>
#include <openvic-simulation/types/UnitBranchType.hpp>

namespace OpenVic {
	struct BuildingInstance;
	struct CountryInstance;
	struct ProvinceInstance;

	class ModelSingleton : public godot::Object {
		GDCLASS(ModelSingleton, godot::Object)

		static inline ModelSingleton* singleton = nullptr;

	protected:
		static void _bind_methods();

	public:
		static ModelSingleton* get_singleton();

		ModelSingleton();
		~ModelSingleton();

	private:
		GFX::Actor const* get_actor(std::string_view name, bool error_on_fail = true) const;
		GFX::Actor const* get_cultural_actor(
			std::string_view culture, std::string_view name, std::string_view fallback_name
		) const;

		using animation_map_t = deque_ordered_map<GFX::Actor::Animation const*, godot::Dictionary>;
		using model_map_t = deque_ordered_map<GFX::Actor const*, godot::Dictionary>;

		animation_map_t animation_cache;
		model_map_t model_cache;

		godot::Dictionary get_animation_dict(GFX::Actor::Animation const& animation);
		godot::Dictionary get_model_dict(GFX::Actor const& actor);

		// What was last returned about the model in a province, to find out which ones have to be updated
		struct shown_unit_t {
			unique_id_t id = 0;
			UnitType const* type = nullptr;
			CountryInstance const* country = nullptr;
			ProvinceInstance const* next_province = nullptr; // nullptr if not moving

			bool operator==(shown_unit_t const&) const = default;
		};
		std::vector<shown_unit_t> shown_units;

		template<unit_branch_t Branch>
		static shown_unit_t get_shown_unit(
			std::span<const std::reference_wrapper<UnitInstanceGroupBranched<Branch>>> units
		);

		template<unit_branch_t Branch>
		bool add_unit_dict(
			std::span<const std::reference_wrapper<UnitInstanceGroupBranched<Branch>>> units,
			godot::TypedArray<godot::Dictionary>& unit_array
		);

		bool add_building_dict(
			BuildingInstance const& building,
			ProvinceInstance const& province,
			godot::TypedArray<godot::Dictionary>& building_array
		);

	public:
		// All unit models, for the start of a session
		godot::TypedArray<godot::Dictionary> get_units();
		// Changes since the last call to this or get_units: "removed" has the ids of units whose model should disappear, "units"
		// has the same dictionaries as get_units for new, moved or changed ones
		godot::Dictionary get_unit_changes();
		godot::Dictionary get_cultural_gun_model(godot::String const& culture);
		godot::Dictionary get_cultural_helmet_model(godot::String const& culture);

		godot::Dictionary get_flag_model(bool floating);

		godot::TypedArray<godot::Dictionary> get_buildings();
	};
}
