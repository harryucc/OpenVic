#include "GameSingleton.hpp"

#include <algorithm>
#include <cstdint>
#include <functional>
#include <span>
#include <utility>
#include <vector>

#include <godot_cpp/classes/time.hpp>
#include <godot_cpp/core/error_macros.hpp>
#include <godot_cpp/variant/packed_string_array.hpp>
#include <godot_cpp/variant/utility_functions.hpp>

#include <openvic-simulation/DefinitionManager.hpp>
#include <openvic-simulation/core/memory/String.hpp>
#include <openvic-simulation/core/memory/Vector.hpp>
#include <openvic-simulation/core/object/FixedPoint/Math.hpp>
#include <openvic-simulation/dataloader/ModManager.hpp>
#include <openvic-simulation/map/Crime.hpp>
#include <openvic-simulation/types/TypedIndices.hpp>
#include <openvic-simulation/utility/Logger.hpp>

#include <range/v3/algorithm/contains.hpp>

#include <spdlog/sinks/callback_sink.h>
#include <spdlog/spdlog.h>

#include <type_safe/strong_typedef.hpp>

#include "openvic-extension/core/Bind.hpp"
#include "openvic-extension/core/Convert.hpp"
#include "openvic-extension/singletons/AssetManager.hpp"
#include "openvic-extension/singletons/LoadLocalisation.hpp"
#include "openvic-extension/singletons/MenuSingleton.hpp"
#include "openvic-extension/singletons/PlayerSingleton.hpp"
#include "openvic-extension/utility/Utilities.hpp"

using namespace godot;
using namespace OpenVic;

/* Maximum width or height a GPU texture can have. */
static constexpr int32_t GPU_DIM_LIMIT = 0x3FFF;

/* StringNames cannot be constructed until Godot has called StringName::setup(),
 * so we must use these wrapper functions to delay their initialisation. */
StringName const& GameSingleton::_signal_gamestate_updated() {
	static const StringName signal_gamestate_updated = "gamestate_updated";
	return signal_gamestate_updated;
}
StringName const& GameSingleton::_signal_province_owners_changed() {
	static const StringName signal_province_owners_changed = "province_owners_changed";
	return signal_province_owners_changed;
}
StringName const& GameSingleton::_signal_mapmode_changed() {
	static const StringName signal_mapmode_changed = "mapmode_changed";
	return signal_mapmode_changed;
}

void GameSingleton::_bind_methods() {
	OV_BIND_SMETHOD(setup_logger);

	OV_BIND_METHOD(GameSingleton::load_defines_compatibility_mode, { "mods" }, DEFVAL(PackedStringArray()));
	OV_BIND_METHOD(GameSingleton::set_compatibility_mode_roots, { "path" });

	OV_BIND_SMETHOD(search_for_game_path, { "hint_path" }, DEFVAL(String {}));
	OV_BIND_METHOD(GameSingleton::lookup_file_path, { "path" });

	OV_BIND_METHOD(GameSingleton::get_mod_info);

	OV_BIND_METHOD(GameSingleton::get_bookmark_info);
	OV_BIND_METHOD(GameSingleton::setup_game, { "bookmark_index" });
	OV_BIND_METHOD(GameSingleton::is_game_instance_setup);
	OV_BIND_METHOD(GameSingleton::is_bookmark_loaded);

	OV_BIND_METHOD(GameSingleton::start_game_session);
	OV_BIND_METHOD(GameSingleton::end_game_session);
	OV_BIND_METHOD(GameSingleton::is_game_session_active);

	OV_BIND_METHOD(GameSingleton::get_province_owner_identifier, { "province_number" });
	OV_BIND_METHOD(GameSingleton::get_province_number_from_uv_coords, { "coords" });

	OV_BIND_METHOD(GameSingleton::get_map_width);
	OV_BIND_METHOD(GameSingleton::get_map_height);
	OV_BIND_METHOD(GameSingleton::get_map_dims);
	OV_BIND_METHOD(GameSingleton::get_map_aspect_ratio);
	OV_BIND_METHOD(GameSingleton::get_bookmark_start_position);
	OV_BIND_METHOD(GameSingleton::get_terrain_texture);
	OV_BIND_METHOD(GameSingleton::get_flag_dims);
	OV_BIND_METHOD(GameSingleton::get_flag_sheet_texture);
	OV_BIND_METHOD(GameSingleton::get_province_shape_image_subdivisions);
	OV_BIND_METHOD(GameSingleton::get_province_shape_texture);
	OV_BIND_METHOD(GameSingleton::get_province_colour_texture);
	OV_BIND_METHOD(GameSingleton::get_province_owner_texture);

	OV_BIND_METHOD(GameSingleton::get_coast_distance_texture);

	OV_BIND_METHOD(GameSingleton::get_province_names);
	OV_BIND_METHOD(GameSingleton::get_country_names);

	OV_BIND_METHOD(GameSingleton::get_mapmode_count);
	OV_BIND_METHOD(GameSingleton::get_mapmode_identifier, { "index" });
	OV_BIND_METHOD(GameSingleton::get_mapmode_localisation_key, { "index" });
	OV_BIND_METHOD(GameSingleton::get_current_mapmode_index);
	OV_BIND_METHOD(GameSingleton::set_mapmode, { "index" });
	OV_BIND_METHOD(GameSingleton::set_highlighted_provinces, { "candidates", "picked" });
	OV_BIND_METHOD(GameSingleton::is_parchment_mapmode_allowed);

	OV_BIND_METHOD(GameSingleton::update_clock);

	ADD_SIGNAL(MethodInfo(_signal_gamestate_updated()));
	ADD_SIGNAL(MethodInfo(_signal_mapmode_changed(), PropertyInfo(Variant::INT, "index")));
	ADD_SIGNAL(MethodInfo(_signal_province_owners_changed()));
}

GameSingleton* GameSingleton::get_singleton() {
	return singleton;
}

void GameSingleton::_on_gamestate_updated() {
	// Finish any unfinished day first, so waiting for it isn't counted as interface time
	await_background_tick();

	Time const& time = *Time::get_singleton();
	const uint64_t start_usec = time.get_ticks_usec();
	_update_colour_image();
	const uint64_t colours_usec = time.get_ticks_usec();
	emit_signal(_signal_gamestate_updated());
	const uint64_t menus_usec = time.get_ticks_usec();
	gamestate_updated();
	const uint64_t end_usec = time.get_ticks_usec();

	// This all blocks drawing, so say which part was slow when it takes most of a 60 fps frame
	static constexpr uint64_t SLOW_UPDATE_USEC = 12000;
	if (end_usec - start_usec >= SLOW_UPDATE_USEC) {
		spdlog::info(
			"Slow interface update in ms: map colours {}, menus {}, budget and score {}",
			(colours_usec - start_usec) / 1000, (menus_usec - colours_usec) / 1000, (end_usec - menus_usec) / 1000
		);
	}
}

/* REQUIREMENTS:
 * MAP-21, MAP-23, MAP-25, MAP-32, MAP-33, MAP-34
 */
GameSingleton::GameSingleton() :
	game_manager { std::bind(&GameSingleton::_on_gamestate_updated, this),
	               std::bind(&Time::get_ticks_usec, Time::get_singleton()),
	               std::bind(&Time::get_ticks_msec, Time::get_singleton()) } {
	ERR_FAIL_COND(singleton != nullptr);
	singleton = this;
}

GameSingleton::~GameSingleton() {
	ERR_FAIL_COND(singleton != this);
	singleton = nullptr;
}

void GameSingleton::setup_logger() {
	spdlog::sink_ptr godot_sink = std::make_shared<spdlog::sinks::callback_sink_mt>([](spdlog::details::log_msg const& msg) {
		std::string_view payload { msg.payload.begin(), msg.payload.end() };

		switch (msg.level) {
			using namespace spdlog::level;
		case info: UtilityFunctions::print_rich("[[color=green]info[/color]] ", convert_to<String>(payload)); break;
		case warn:
			godot::_err_print_error(
				msg.source.funcname, msg.source.filename, msg.source.line, convert_to<String>(payload), false, true
			);
			break;
		case err:
			godot::_err_print_error(
				msg.source.funcname, msg.source.filename, msg.source.line, convert_to<String>(payload), false, false
			);
			break;
		case critical:
			godot::_err_print_error(
				msg.source.funcname, msg.source.filename, msg.source.line, convert_to<String>(payload), true, true
			);
			break;
		case trace:
		case debug: UtilityFunctions::print_verbose(convert_to<String>(payload));
		default:    break;
		}
	});

	spdlog::default_logger_raw()->sinks().pop_back();
	spdlog::default_logger_raw()->sinks().push_back(std::move(godot_sink));
}

TypedArray<Dictionary> GameSingleton::get_mod_info() const {
	static const StringName identifier_key = "identifier";
	static const StringName dependencies_key = "dependencies";
	static const StringName is_loaded_key = "is_loaded";

	TypedArray<Dictionary> results;

	ModManager const& mod_manager = game_manager.get_mod_manager();
	const forwardable_span<const std::reference_wrapper<const Mod>> loaded_mods = mod_manager.get_loaded_mods();

	for (Mod const& mod : mod_manager.get_mods()) {
		Dictionary mod_info_dictionary;

		mod_info_dictionary[identifier_key] = convert_to<String>(mod.get_identifier());

		mod_info_dictionary[dependencies_key] = [&]() -> PackedStringArray {
			PackedStringArray result;
			for (std::string_view dep_id : mod.get_dependencies()) {
				result.push_back(convert_to<String>(dep_id));
			}
			return result;
		}();

		mod_info_dictionary[is_loaded_key] = ranges::contains(loaded_mods, mod);
		results.push_back(mod_info_dictionary);
	}

	return results;
}

TypedArray<Dictionary> GameSingleton::get_bookmark_info() const {
	static const StringName bookmark_info_name_key = "bookmark_name";
	static const StringName bookmark_info_date_key = "bookmark_date";

	TypedArray<Dictionary> results;

	BookmarkManager const& bookmark_manager =
		game_manager.get_definition_manager().get_history_manager().get_bookmark_manager();

	for (Bookmark const& bookmark : bookmark_manager.get_bookmarks()) {
		Dictionary bookmark_info;

		bookmark_info[bookmark_info_name_key] = convert_to<String>(bookmark.get_name());
		bookmark_info[bookmark_info_date_key] = Utilities::date_to_formatted_string(bookmark.date, false);

		results.push_back(bookmark_info);
	}

	return results;
}

godot::Error GameSingleton::setup_game(int32_t bookmark_index) {
	DefinitionManager const& definition_manager = game_manager.get_definition_manager();
	Bookmark const* bookmark = definition_manager.get_history_manager().get_bookmark_manager().get_bookmark_by_index(
		bookmark_index_t(bookmark_index)
	);
	ERR_FAIL_NULL_V_MSG(bookmark, FAILED, Utilities::format("Failed to get bookmark with index: %d", bookmark_index));

	/* The game is set up while the player is still choosing a country, so they can go back and pick another start date. */
	if (get_instance_manager() != nullptr) {
		ERR_FAIL_COND_V_MSG(is_game_session_active(), FAILED, "Cannot setup a game while another one is being played!");
		end_game_session();
	}

	bool ret = game_manager.setup_instance(*bookmark);

	// TODO - remove this temporary crime assignment
	InstanceManager* instance_manager = get_instance_manager();
	ERR_FAIL_NULL_V_MSG(instance_manager, FAILED, "Failed to setup instance manager!");

	CrimeManager const& crime_manager = definition_manager.get_crime_manager();
	for (ProvinceInstance& province : instance_manager->get_map_instance().get_province_instances()) {
		const crime_index_t crime_index = crime_index_t(
			type_safe::get(province.index) % crime_manager.get_crime_modifier_count()
		);
		province.set_crime(crime_manager.get_crime_modifier_by_index(crime_index));
	}

	/* Only the suggested country, the player can choose another one before the game starts. */
	CountryInstanceManager& country_instance_manager = instance_manager->get_country_instance_manager();
	CountryInstance* starting_country = country_instance_manager.get_country_instance_by_identifier("ENG");
	if (starting_country == nullptr || !starting_country->exists()) {
		starting_country = nullptr;
		for (CountryInstance& country : country_instance_manager.get_country_instances()) {
			if (country.exists() && !country.is_rebel_country() &&
			    (starting_country == nullptr || country.get_total_rank() < starting_country->get_total_rank())) {
				starting_country = &country;
			}
		}
	}

	PlayerSingleton& player_singleton = *PlayerSingleton::get_singleton();
	player_singleton.set_player_country(starting_country);
	ERR_FAIL_NULL_V(player_singleton.get_player_country(), FAILED);

	return ERR(ret);
}

bool GameSingleton::is_game_instance_setup() const {
	return game_manager.is_game_instance_setup();
}

bool GameSingleton::is_bookmark_loaded() const {
	return game_manager.is_bookmark_loaded();
}

godot::Error GameSingleton::start_game_session() {
	const bool ret = game_manager.start_game_session();
	/* The player's country only stands out on the map until the game starts. */
	return ERR(_update_colour_image() == OK && ret);
}

godot::Error GameSingleton::end_game_session() {
	PlayerSingleton::get_singleton()->reset_player_singleton();
	highlighted_candidates.clear();
	highlighted_picked.clear();
	/* Makes sure province_owners_changed is emitted for the next game, even if it starts with the same owners. */
	province_owner_data.clear();
	return ERR(game_manager.end_game_session());
}

bool GameSingleton::is_game_session_active() const {
	return game_manager.is_game_session_active();
}

String GameSingleton::get_province_owner_identifier(int32_t province_number) const {
	InstanceManager const* instance_manager = get_instance_manager();
	if (instance_manager == nullptr || province_number <= ProvinceDefinition::NULL_PROVINCE_NUMBER) {
		return {};
	}

	ProvinceInstance const* const province =
		instance_manager->get_map_instance().get_province_instance_from_number(province_number);
	CountryInstance const* const owner = province != nullptr ? province->get_owner() : nullptr;
	return owner != nullptr ? convert_to<String>(owner->get_identifier()) : String {};
}

int32_t GameSingleton::get_province_number_from_uv_coords(Vector2 const& coords) const {
	const Vector2 pos = coords.posmod(1.0f) * get_map_dims();
	return get_definition_manager().get_map_definition().get_province_number_at(convert_to<ivec2_t>(pos));
}

int32_t GameSingleton::get_map_width() const {
	return get_definition_manager().get_map_definition().get_width();
}

int32_t GameSingleton::get_map_height() const {
	return get_definition_manager().get_map_definition().get_height();
}

Vector2i GameSingleton::get_map_dims() const {
	return convert_to<Vector2i>(get_definition_manager().get_map_definition().get_dims());
}

float GameSingleton::get_map_aspect_ratio() const {
	return static_cast<float>(get_map_width()) / static_cast<float>(get_map_height());
}

Vector2 GameSingleton::normalise_map_position(fvec2_t const& position) const {
	return convert_to<Vector2>(position) / get_map_dims();
}

Vector2 GameSingleton::get_billboard_pos(ProvinceDefinition const& province) const {
	return normalise_map_position(province.get_city_position());
}

Vector2 GameSingleton::get_bookmark_start_position() const {
	InstanceManager const* instance_manager = get_instance_manager();
	ERR_FAIL_NULL_V(instance_manager, {});

	// TODO - What if game started from save rather than bookmark? Does a save game store which bookmark it originated from?

	Bookmark const* bookmark = instance_manager->get_bookmark();
	ERR_FAIL_NULL_V(bookmark, {});

	return normalise_map_position(bookmark->initial_camera_position);
}

Ref<Texture2DArray> GameSingleton::get_terrain_texture() const {
	return terrain_texture;
}

Ref<Image> GameSingleton::get_flag_sheet_image() const {
	return flag_sheet_image;
}

Ref<ImageTexture> GameSingleton::get_flag_sheet_texture() const {
	return flag_sheet_texture;
}

int32_t GameSingleton::get_flag_sheet_index(const country_index_t country_index, StringName const& flag_type) const {
	const uint64_t index = static_cast<uint64_t>(type_safe::get(country_index));
	ERR_FAIL_COND_V_MSG(
		index < 0 || index >= get_definition_manager().get_country_definition_manager().get_country_definition_count(),
		-1,
		Utilities::format("Invalid country index: %d", index)
	);

	const typename decltype(flag_type_index_map)::ConstIterator it = flag_type_index_map.find(flag_type);
	ERR_FAIL_COND_V_MSG(it == flag_type_index_map.end(), -1, Utilities::format("Invalid flag type %s", flag_type));

	return flag_type_index_map.size() * index + it->value;
}

Rect2i GameSingleton::get_flag_sheet_rect(int32_t flag_index) const {
	ERR_FAIL_COND_V_MSG(
		flag_index < 0 || flag_index >= flag_sheet_count, {}, Utilities::format("Invalid flag sheet index: %d", flag_index)
	);

	return { Vector2i { flag_index % flag_sheet_dims.x, flag_index / flag_sheet_dims.x } * flag_dims, flag_dims };
}

Rect2i GameSingleton::get_flag_sheet_rect(const country_index_t country_index, StringName const& flag_type) const {
	return get_flag_sheet_rect(get_flag_sheet_index(country_index, flag_type));
}

Vector2i GameSingleton::get_province_shape_image_subdivisions() const {
	return image_subdivisions;
}

Ref<Texture2DArray> GameSingleton::get_province_shape_texture() const {
	return province_shape_texture;
}

Ref<ImageTexture> GameSingleton::get_province_colour_texture() const {
	return province_colour_texture;
}

Ref<ImageTexture> GameSingleton::get_province_owner_texture() const {
	return province_owner_texture;
}

void GameSingleton::set_highlighted_provinces(PackedInt32Array const& candidates, PackedInt32Array const& picked) {
	highlighted_candidates = candidates;
	highlighted_picked = picked;
	_update_colour_image();
}

/* Replaces the colours of the mapmode on land, where the arrays have one entry per province number. */
static void highlight_provinces(
	MapInstance const& map_instance, PackedInt32Array const& candidates, PackedInt32Array const& picked, uint8_t* colours
) {
	static constexpr colour_argb_t CANDIDATE_COLOUR { 0x8F, 0xB8, 0x6B, 0xFF };
	static constexpr colour_argb_t CANDIDATE_STRIPE_COLOUR { 0xB9, 0xD8, 0x9A, 0xFF };
	static constexpr colour_argb_t PICKED_COLOUR { 0xE3, 0xB2, 0x3C, 0xFF };

	Mapmode::base_stripe_t* const stripes = reinterpret_cast<Mapmode::base_stripe_t*>(colours);
	const auto fade = [](colour_argb_t colour) -> colour_argb_t {
		const int32_t grey = (colour.red + colour.green + colour.blue) / 3;
		const auto mix = [grey](int32_t value) -> uint8_t {
			return static_cast<uint8_t>((value + grey * 2 + 0xE0 * 3) / 6);
		};
		return { mix(colour.red), mix(colour.green), mix(colour.blue), colour.alpha };
	};
	for (ProvinceInstance const& province : map_instance.get_province_instances()) {
		if (province.province_definition.is_water()) {
			continue;
		}
		const int32_t number = province.province_definition.get_province_number();
		if (picked.has(number)) {
			stripes[number] = PICKED_COLOUR;
		} else if (candidates.has(number)) {
			stripes[number] = { CANDIDATE_COLOUR, CANDIDATE_STRIPE_COLOUR };
		} else {
			stripes[number] = { fade(stripes[number].base_colour), fade(stripes[number].stripe_colour) };
		}
	}
}

godot::Error GameSingleton::_update_colour_image() {
	MapDefinition const& map_definition = get_definition_manager().get_map_definition();
	ERR_FAIL_COND_V_MSG(
		!map_definition.province_definitions_are_locked(),
		FAILED,
		"Cannot generate province colour image before provinces are locked!"
	);

	/* We reshape the list of colours into a square, as each texture dimensions cannot exceed 16384. */
	static constexpr int32_t PROVINCE_INDEX_SQRT = 1 << (sizeof(ProvinceDefinition::index_t) * CHAR_BIT / 2);
	static constexpr int32_t colour_image_width = PROVINCE_INDEX_SQRT * sizeof(Mapmode::base_stripe_t) / sizeof(colour_argb_t);
	/* Province count + null province, rounded up to next multiple of PROVINCE_INDEX_SQRT.
	 * Rearranged from: (map_definition.get_province_definition_count() + 1) + (PROVINCE_INDEX_SQRT - 1) */
	const int32_t colour_image_height =
		(map_definition.get_province_definition_count() + PROVINCE_INDEX_SQRT) / PROVINCE_INDEX_SQRT;

	static PackedByteArray colour_data_array;
	const int64_t colour_data_array_size = colour_image_width * colour_image_height * sizeof(colour_argb_t);
	ERR_FAIL_COND_V(colour_data_array.resize(colour_data_array_size) != OK, FAILED);

	godot::Error err = OK;

	InstanceManager const* instance_manager = get_instance_manager();
	PlayerSingleton const& player_singleton = *PlayerSingleton::get_singleton();
	MapmodeManager const& mapmode_manager = get_definition_manager().get_mapmode_manager();
	if (instance_manager != nullptr &&
	    !mapmode_manager.generate_mapmode_colours(
			instance_manager->get_map_instance(),
			mapmode,
			player_singleton.get_player_country(),
			player_singleton.get_selected_province(),
			colour_data_array.ptrw()
		)) {
		err = FAILED;
	}
	if (instance_manager != nullptr && !highlighted_candidates.is_empty()) {
		highlight_provinces(
			instance_manager->get_map_instance(), highlighted_candidates, highlighted_picked, colour_data_array.ptrw()
		);
	}

	/* While the player is choosing a country, fade all others so that the chosen one stands out. */
	CountryInstance const* const player_country = player_singleton.get_player_country();
	if (instance_manager != nullptr && player_country != nullptr && !is_game_session_active()) {
		static constexpr colour_argb_t::value_type FADED_ALPHA = 0x60;
		Mapmode::base_stripe_t* const colours = reinterpret_cast<Mapmode::base_stripe_t*>(colour_data_array.ptrw());
		for (ProvinceInstance const& province : instance_manager->get_map_instance().get_province_instances()) {
			if (!province.province_definition.is_water() && province.get_owner() != player_country) {
				Mapmode::base_stripe_t& colour = colours[province.province_definition.get_province_number()];
				colour.base_colour = colour.base_colour.with_alpha(FADED_ALPHA);
				colour.stripe_colour = colour.stripe_colour.with_alpha(FADED_ALPHA);
			}
		}
	}

	if (province_colour_image.is_null()) {
		province_colour_image.instantiate();
		ERR_FAIL_NULL_V_EDMSG(province_colour_image, FAILED, "Failed to create province colour image");
	}
	/* Width is doubled as each province has a (base, stripe) colour pair. */
	province_colour_image->set_data(colour_image_width, colour_image_height, false, Image::FORMAT_RGBA8, colour_data_array);
	if (province_colour_texture.is_null()) {
		province_colour_texture = ImageTexture::create_from_image(province_colour_image);
		ERR_FAIL_NULL_V_EDMSG(province_colour_texture, FAILED, "Failed to create province colour texture");
	} else {
		province_colour_texture->update(province_colour_image);
	}

	const godot::Error owner_err = _update_owner_image();
	return err != OK ? err : owner_err;
}

godot::Error GameSingleton::_update_owner_image() {
	/* Same layout as the province colour image, but with a single pixel per province. */
	static constexpr int32_t OWNER_IMAGE_WIDTH = 1 << (sizeof(ProvinceDefinition::index_t) * CHAR_BIT / 2);
	static constexpr int32_t BYTES_PER_PROVINCE = 2;
	const int32_t owner_image_height =
		(get_definition_manager().get_map_definition().get_province_definition_count() + OWNER_IMAGE_WIDTH) / OWNER_IMAGE_WIDTH;

	PackedByteArray owner_data;
	ERR_FAIL_COND_V(owner_data.resize(OWNER_IMAGE_WIDTH * owner_image_height * BYTES_PER_PROVINCE) != OK, FAILED);
	owner_data.fill(0);

	InstanceManager const* instance_manager = get_instance_manager();
	if (instance_manager != nullptr) {
		uint8_t* const owner_bytes = owner_data.ptrw();
		for (ProvinceInstance const& province : instance_manager->get_map_instance().get_province_instances()) {
			CountryInstance const* const owner = province.get_owner();
			if (owner != nullptr) {
				/* 0 is reserved for provinces without an owner. */
				const uint32_t owner_number = static_cast<uint32_t>(type_safe::get(owner->index)) + 1;
				uint8_t* const target = owner_bytes + province.province_definition.get_province_number() * BYTES_PER_PROVINCE;
				target[0] = owner_number & 0xFF;
				target[1] = (owner_number >> 8) & 0xFF;
			}
		}
	}

	/* Provinces rarely change owner, so most of the time there is nothing to send to the GPU. */
	if (province_owner_texture.is_valid() && owner_data == province_owner_data) {
		return OK;
	}

	const Ref<Image> owner_image =
		Image::create_from_data(OWNER_IMAGE_WIDTH, owner_image_height, false, Image::FORMAT_RG8, owner_data);
	ERR_FAIL_NULL_V_EDMSG(owner_image, FAILED, "Failed to create province owner image");
	if (province_owner_texture.is_null()) {
		province_owner_texture = ImageTexture::create_from_image(owner_image);
		ERR_FAIL_NULL_V_EDMSG(province_owner_texture, FAILED, "Failed to create province owner texture");
	} else {
		province_owner_texture->update(owner_image);
	}
	province_owner_data = owner_data;
	if (instance_manager != nullptr) {
		MenuSingleton::get_singleton()->_population_menu_update_provinces();
	}
	emit_signal(_signal_province_owners_changed());
	return OK;
}

Ref<ImageTexture> GameSingleton::get_coast_distance_texture() const {
	return coast_distance_texture;
}

/* The distance between the points in province_land_points, in map pixels. */
static constexpr int32_t LAND_POINT_SPACING = 3;

TypedArray<Dictionary> GameSingleton::get_country_names() const {
	static const StringName name_key = "name";
	static const StringName curve_key = "curve";
	static const StringName height_key = "height";
	/* Parts of a country which aren't connected to its capital only get a name if they are at least this large. */
	static constexpr size_t MIN_SEPARATE_AREA = 6000 / (LAND_POINT_SPACING * LAND_POINT_SPACING);

	InstanceManager const* instance_manager = get_instance_manager();
	if (instance_manager == nullptr || province_land_points.empty()) {
		return {};
	}
	MapInstance const& map_instance = instance_manager->get_map_instance();
	const float map_width = get_map_width();

	TypedArray<Dictionary> ret;
	std::vector<bool> is_visited(province_land_points.size());
	/* The provinces of one connected area, with how far to move each one so that areas crossing the map's edge stay whole. */
	std::vector<std::pair<ProvinceInstance const*, float>> area;
	std::vector<MapGeometry::point_t> points;

	for (ProvinceInstance const& first_province : map_instance.get_province_instances()) {
		CountryInstance const* const owner = first_province.get_owner();
		if (owner == nullptr || is_visited[first_province.province_definition.get_province_number()]) {
			continue;
		}

		area.clear();
		points.clear();
		bool has_capital = false;
		is_visited[first_province.province_definition.get_province_number()] = true;
		area.emplace_back(&first_province, 0.0f);
		for (size_t i = 0; i < area.size(); ++i) {
			const auto [province, offset] = area[i];
			has_capital |= province == owner->get_capital();
			for (MapGeometry::point_t const& point : province_land_points[province->province_definition.get_province_number()]) {
				points.push_back({ point.x + offset, point.y });
			}

			const float centre_x = static_cast<float>(province->province_definition.get_centre().x);
			for (ProvinceDefinition::adjacency_t const& adjacency : province->province_definition.get_adjacencies()) {
				using enum ProvinceDefinition::adjacency_t::type_t;
				if (adjacency.get_type() != LAND && adjacency.get_type() != IMPASSABLE) {
					continue;
				}
				ProvinceDefinition const& neighbour_definition = adjacency.get_to();
				const size_t neighbour_number = neighbour_definition.get_province_number();
				ProvinceInstance const* const neighbour =
					map_instance.get_province_instance_from_number(neighbour_definition.get_province_number());
				if (neighbour == nullptr || neighbour->get_owner() != owner || is_visited[neighbour_number]) {
					continue;
				}
				is_visited[neighbour_number] = true;
				const float distance = static_cast<float>(neighbour_definition.get_centre().x) - centre_x;
				const float wrap = distance > map_width / 2.0f ? -map_width : distance < -map_width / 2.0f ? map_width : 0.0f;
				area.emplace_back(neighbour, offset + wrap);
			}
		}

		if (!has_capital && points.size() < MIN_SEPARATE_AREA) {
			continue;
		}

		const String name = Utilities::get_country_name(*this, *owner);
		const MapGeometry::name_position_t position =
			MapGeometry::calculate_name_position(points, LAND_POINT_SPACING, name.length());
		if (position.curve.empty()) {
			continue;
		}

		PackedVector2Array curve;
		for (MapGeometry::point_t const& point : position.curve) {
			curve.push_back(Vector2 { point.x, point.y } / get_map_dims());
		}
		Dictionary name_dict;
		name_dict[name_key] = name;
		name_dict[curve_key] = curve;
		name_dict[height_key] = position.letter_height / get_map_height();
		ret.push_back(name_dict);
	}

	return ret;
}

godot::Error GameSingleton::_load_coast_distances() {
	MapDefinition const& map_definition = get_definition_manager().get_map_definition();
	const Vector2i map_dims = get_map_dims();

	std::vector<uint8_t> is_water;
	is_water.reserve(map_definition.get_province_shape_image().size());
	for (MapDefinition::shape_pixel_t const& pixel : map_definition.get_province_shape_image()) {
		/* Terrain index 0 is water. */
		is_water.push_back(pixel.terrain == 0);
	}
	const std::vector<float> distances = MapGeometry::calculate_coast_distances(is_water, map_dims.x, map_dims.y);
	ERR_FAIL_COND_V_MSG(distances.empty(), FAILED, "Failed to calculate distances to the coast!");

	/* Leave out pixels if the map is too large for a single texture. */
	const int32_t step = 1 + (std::max(map_dims.x, map_dims.y) - 1) / GPU_DIM_LIMIT;
	const Vector2i image_dims = map_dims / step;
	PackedByteArray image_data;
	ERR_FAIL_COND_V(
		image_data.resize(static_cast<int64_t>(image_dims.x) * image_dims.y * sizeof(uint16_t)) != OK, FAILED
	);
	uint16_t* target = reinterpret_cast<uint16_t*>(image_data.ptrw());
	for (int32_t y = 0; y < image_dims.y; ++y) {
		for (int32_t x = 0; x < image_dims.x; ++x) {
			*target++ = Math::make_half_float(distances[static_cast<size_t>(y) * step * map_dims.x + x * step]);
		}
	}

	const Ref<Image> image = Image::create_from_data(image_dims.x, image_dims.y, false, Image::FORMAT_RH, image_data);
	ERR_FAIL_NULL_V_EDMSG(image, FAILED, "Failed to create coast distance image");
	coast_distance_texture = ImageTexture::create_from_image(image);
	ERR_FAIL_NULL_V_EDMSG(coast_distance_texture, FAILED, "Failed to create coast distance texture");
	return OK;
}

void GameSingleton::_load_province_land_points() {
	MapDefinition const& map_definition = get_definition_manager().get_map_definition();
	const Vector2i map_dims = get_map_dims();
	const std::span<const MapDefinition::shape_pixel_t> pixels = map_definition.get_province_shape_image();

	province_land_points.assign(map_definition.get_province_definition_count() + 1, {});
	for (int32_t y = LAND_POINT_SPACING / 2; y < map_dims.y; y += LAND_POINT_SPACING) {
		for (int32_t x = LAND_POINT_SPACING / 2; x < map_dims.x; x += LAND_POINT_SPACING) {
			MapDefinition::shape_pixel_t const& pixel = pixels[static_cast<size_t>(y) * map_dims.x + x];
			const size_t province_number = pixel.province_number;
			if (pixel.terrain != 0 && province_number < province_land_points.size()) {
				province_land_points[province_number].push_back({ x + 0.5f, y + 0.5f });
			}
		}
	}
}

TypedArray<Dictionary> GameSingleton::get_province_names() const {
	static const StringName identifier_key = "identifier";
	static const StringName position_key = "position";
	static const StringName rotation_key = "rotation";
	static const StringName scale_key = "scale";

	MapDefinition const& map_definition = get_definition_manager().get_map_definition();

	TypedArray<Dictionary> ret;
	ERR_FAIL_COND_V(ret.resize(map_definition.get_province_definition_count()) != OK, {});

	for (ProvinceDefinition const& province : map_definition.get_province_definitions()) {
		Dictionary province_dict;

		province_dict[identifier_key] = convert_to<String>(province.get_identifier());
		province_dict[position_key] = normalise_map_position(province.get_text_position());

		const float rotation = static_cast<float>(province.get_text_rotation());
		if (rotation != 0.0f) {
			province_dict[rotation_key] = rotation;
		}

		const float scale = static_cast<float>(province.get_text_scale());
		if (scale != 1.0f) {
			province_dict[scale_key] = scale;
		}

		ret[static_cast<uint64_t>(type_safe::get(province.index))] = province_dict;
	}

	return ret;
}

int32_t GameSingleton::get_mapmode_count() const {
	return get_definition_manager().get_mapmode_manager().get_mapmode_count();
}

String GameSingleton::get_mapmode_identifier(int32_t index) const {
	Mapmode const* identifier_mapmode = get_definition_manager().get_mapmode_manager().get_mapmode_by_index(
		map_mode_index_t(index)
	);
	if (identifier_mapmode != nullptr) {
		return convert_to<String>(identifier_mapmode->get_identifier());
	}
	return String {};
}

String GameSingleton::get_mapmode_localisation_key(int32_t index) const {
	Mapmode const* localisation_key_mapmode = get_definition_manager().get_mapmode_manager().get_mapmode_by_index(
		map_mode_index_t(index)
	);
	if (localisation_key_mapmode != nullptr) {
		return convert_to<String>(localisation_key_mapmode->get_localisation_key());
	}
	return String {};
}

int32_t GameSingleton::get_current_mapmode_index() const {
	return type_safe::get(mapmode->index);
}

godot::Error GameSingleton::set_mapmode(int32_t index) {
	Mapmode const* new_mapmode = get_definition_manager().get_mapmode_manager().get_mapmode_by_index(map_mode_index_t(index));
	ERR_FAIL_NULL_V_MSG(new_mapmode, FAILED, Utilities::format("Failed to find mapmode with index: %d", index));
	mapmode = new_mapmode;
	const godot::Error err = _update_colour_image();
	emit_signal(_signal_mapmode_changed(), static_cast<uint64_t>(type_safe::get(mapmode->index)));
	return err;
}

bool GameSingleton::is_parchment_mapmode_allowed() const {
	/* Disallows parchment mapmode, e.g. for the cosmetic terrain mapmode */
	return mapmode->is_parchment_mapmode_allowed;
}

godot::Error GameSingleton::update_clock() {
	return ERR(game_manager.update_clock());
}

godot::Error GameSingleton::_load_map_images() {
	ERR_FAIL_COND_V_MSG(province_shape_texture.is_valid(), FAILED, "Map images have already been loaded!");

	godot::Error err = OK;

	const Vector2i map_dims = get_map_dims();

	// For each dimension of the image, this finds the small number of equal subdivisions
	// required get the individual texture dims under GPU_DIM_LIMIT
	for (int i = 0; i < 2; ++i) {
		image_subdivisions[i] = 1;
		while (map_dims[i] / image_subdivisions[i] > GPU_DIM_LIMIT || map_dims[i] % image_subdivisions[i] != 0) {
			++image_subdivisions[i];
		}
	}

	MapDefinition::shape_pixel_t const* province_shape_data =
		get_definition_manager().get_map_definition().get_province_shape_image().data();

	const Vector2i divided_dims = map_dims / image_subdivisions;
	const int64_t subdivision_width = divided_dims.x * sizeof(MapDefinition::shape_pixel_t);
	const int64_t subdivision_size = subdivision_width * divided_dims.y;

	TypedArray<Image> province_shape_images;
	ERR_FAIL_COND_V(province_shape_images.resize(image_subdivisions.x * image_subdivisions.y) != OK, FAILED);

	PackedByteArray index_data_array;
	ERR_FAIL_COND_V(index_data_array.resize(subdivision_size) != OK, FAILED);

	for (int32_t v = 0; v < image_subdivisions.y; ++v) {
		for (int32_t u = 0; u < image_subdivisions.x; ++u) {

			for (int32_t y = 0; y < divided_dims.y; ++y) {
				memcpy(
					index_data_array.ptrw() + y * subdivision_width,
					province_shape_data + (v * divided_dims.y + y) * map_dims.x + u * divided_dims.x,
					subdivision_width
				);
			}

			const Ref<Image> province_shape_subimage = Image::create_from_data(
				divided_dims.x, divided_dims.y, false, Image::FORMAT_RGB8, index_data_array
			);
			if (province_shape_subimage.is_null()) {
				UtilityFunctions::push_error("Failed to create province shape image (", u, ", ", v, ")");
				err = FAILED;
			}
			province_shape_images[u + v * image_subdivisions.x] = province_shape_subimage;
		}
	}

	province_shape_texture.instantiate();
	if (province_shape_texture->create_from_images(province_shape_images) != OK) {
		UtilityFunctions::push_error("Failed to create terrain texture array!");
		err = FAILED;
	}

	if (_load_coast_distances() != OK) {
		err = FAILED;
	}
	_load_province_land_points();

	if (_update_colour_image() != OK) {
		err = FAILED;
	}

	return err;
}

godot::Error GameSingleton::_load_terrain_variants() {
	ERR_FAIL_COND_V_MSG(terrain_texture.is_valid(), FAILED, "Terrain variants have already been loaded!");

	static const StringName terrain_texturesheet_path = "map/terrain/texturesheet.tga";

	AssetManager* asset_manager = AssetManager::get_singleton();
	ERR_FAIL_NULL_V(asset_manager, FAILED);
	// Load the terrain texture sheet and prepare to slice it up
	Ref<Image> terrain_sheet = asset_manager->get_image(terrain_texturesheet_path, AssetManager::LOAD_FLAG_NONE);
	ERR_FAIL_NULL_V_MSG(
		terrain_sheet, FAILED, Utilities::format("Failed to load terrain texture sheet: %s", terrain_texturesheet_path)
	);

	static constexpr int32_t SHEET_DIMS = 8, SHEET_SIZE = SHEET_DIMS * SHEET_DIMS;

	const int32_t sheet_width = terrain_sheet->get_width(), sheet_height = terrain_sheet->get_height();
	ERR_FAIL_COND_V_MSG(
		sheet_width < 1 || sheet_width % SHEET_DIMS != 0 || sheet_width != sheet_height,
		FAILED,
		Utilities::format(
			"Invalid terrain texture sheet dims: %dx%d (must be square with dims positive multiples of %d)",
			sheet_width,
			sheet_height,
			SHEET_DIMS
		)
	);
	const int32_t slice_size = sheet_width / SHEET_DIMS;

	TypedArray<Image> terrain_images;
	ERR_FAIL_COND_V(terrain_images.resize(SHEET_SIZE + 1) != OK, FAILED);
	{
		/* This is a placeholder image so that we don't have to branch to avoid looking up terrain index 0 (water).
		 * It should never appear in game, and so is bright red to to make it obvious if it slips through. */
		const Ref<Image> water_image = Utilities::make_solid_colour_image(
			{ 1.0f, 0.0f, 0.0f }, slice_size, slice_size, terrain_sheet->get_format()
		);
		ERR_FAIL_NULL_V_EDMSG(water_image, FAILED, "Failed to create water terrain image");
		terrain_images[0] = water_image;
	}

	for (int32_t idx = 0; idx < SHEET_SIZE; ++idx) {
		const Rect2i slice { idx % SHEET_DIMS * slice_size, idx / SHEET_DIMS * slice_size, slice_size, slice_size };
		const Ref<Image> terrain_image = terrain_sheet->get_region(slice);

		ERR_FAIL_COND_V_MSG(
			terrain_image.is_null() || terrain_image->is_empty(),
			FAILED,
			Utilities::format("Failed to extract terrain texture slice %s from %s", slice, terrain_texturesheet_path)
		);

		terrain_images[idx + 1] = terrain_image;
	}

	terrain_texture.instantiate();
	ERR_FAIL_COND_V_MSG(
		terrain_texture->create_from_images(terrain_images) != OK, FAILED, "Failed to create terrain texture array!"
	);
	return OK;
}

godot::Error GameSingleton::_load_flag_sheet() {
	ERR_FAIL_COND_V_MSG(
		flag_sheet_image.is_valid() || flag_sheet_texture.is_valid(),
		FAILED,
		"Flag sheet image and/or texture has already been generated!"
	);

	GovernmentTypeManager const& government_type_manager =
		get_definition_manager().get_politics_manager().get_government_type_manager();
	ERR_FAIL_COND_V_MSG(
		government_type_manager.get_flag_types().empty() || !government_type_manager.government_types_are_locked(),
		FAILED,
		"Cannot load flag images if flag types are empty or government types are not locked!"
	);
	CountryDefinitionManager const& country_definition_manager = get_definition_manager().get_country_definition_manager();
	ERR_FAIL_COND_V_MSG(
		country_definition_manager.country_definitions_empty() || !country_definition_manager.country_definitions_are_locked(),
		FAILED,
		"Cannot load flag images if countries are empty or not locked!"
	);

	AssetManager* asset_manager = AssetManager::get_singleton();
	ERR_FAIL_NULL_V(asset_manager, FAILED);

	/* Generate flag type - index lookup map */
	flag_type_index_map.clear();
	for (std::string_view const& type : government_type_manager.get_flag_types()) {
		flag_type_index_map.insert(convert_to<String>(type), static_cast<int32_t>(flag_type_index_map.size()));
	}

	flag_sheet_count = country_definition_manager.get_country_definition_count() * flag_type_index_map.size();

	std::vector<Ref<Image>> flag_images;
	flag_images.reserve(flag_sheet_count);

	static constexpr Image::Format flag_format = Image::FORMAT_RGB8;

	godot::Error ret = OK;
	for (CountryDefinition const& country : country_definition_manager.get_country_definitions()) {
		const String country_name = convert_to<String>(country.get_identifier());

		for (auto const& [flag_type, flag_type_index] : flag_type_index_map) {
			static const String flag_directory = "gfx/flags/";
			static const String flag_separator = "_";
			static const String flag_extension = ".tga";

			const StringName flag_path =
				flag_directory + country_name + (flag_type.is_empty() ? "" : flag_separator + flag_type) + flag_extension;

			/* Do not cache flag image, they should be freed after the flag sheet has been generated. */
			const Ref<Image> flag_image = asset_manager->get_image(flag_path, AssetManager::LOAD_FLAG_NONE);

			if (flag_image.is_valid()) {

				if (flag_image->get_format() != flag_format) {
					flag_image->convert(flag_format);
				}

				if (flag_image->get_size() != flag_dims) {
					if (flag_image->get_width() > flag_dims.x || flag_image->get_height() > flag_dims.y) {
						UtilityFunctions::push_warning(
							"Flag image ",
							flag_path,
							" (",
							flag_image->get_size(),
							") is larger than the sheet flag size (",
							flag_dims,
							")"
						);
					}

					flag_image->resize(flag_dims.x, flag_dims.y, Image::INTERPOLATE_NEAREST);
				}
			} else {
				UtilityFunctions::push_error("Failed to load flag image: ", flag_path);
				ret = FAILED;
			}

			/* Add flag_image to the vector even if it's null to ensure each flag has the right index. */
			flag_images.push_back(flag_image);
		}
	}

	ERR_FAIL_COND_V(flag_images.size() != flag_sheet_count, FAILED);

	/* Calculate the width that will make the sheet as close to a square as possible (taking flag dimensions into account.) */
	flag_sheet_dims.x =
		fp::sqrt(fixed_point_t { static_cast<int32_t>(flag_images.size()) } * flag_dims.y / flag_dims.x).ceil<int32_t>();

	/* Calculated corresponding height (rounded up). */
	flag_sheet_dims.y = (static_cast<int32_t>(flag_images.size()) + flag_sheet_dims.x - 1) / flag_sheet_dims.x;

	const Vector2i sheet_dims = flag_sheet_dims * flag_dims;

	flag_sheet_image = Image::create(sheet_dims.x, sheet_dims.y, false, flag_format);
	ERR_FAIL_NULL_V_MSG(flag_sheet_image, FAILED, "Failed to create flag sheet image!");

	static const Rect2i flag_rect { { 0, 0 }, flag_dims };

	/* Fill the flag sheet with the flag images. */
	for (int32_t index = 0; index < flag_images.size(); ++index) {
		Ref<Image> const& flag_image = flag_images[index];

		const Vector2i sheet_pos = Vector2i { index % flag_sheet_dims.x, index / flag_sheet_dims.x } * flag_dims;

		if (flag_image.is_valid()) {
			flag_sheet_image->blit_rect(flag_image, flag_rect, sheet_pos);
		} else {
			static const Color error_colour { 1.0f, 0.0f, 1.0f, 1.0f }; /* Magenta */

			flag_sheet_image->fill_rect({ sheet_pos, flag_dims }, error_colour);
		}
	}

	flag_sheet_texture = ImageTexture::create_from_image(flag_sheet_image);
	ERR_FAIL_NULL_V_MSG(flag_sheet_texture, FAILED, "Failed to create flag sheet texture!");

	return ret;
}

godot::Error GameSingleton::set_compatibility_mode_roots(String const& path) {
	Dataloader::path_vector_t roots { convert_to<std::string>(path) };
	ERR_FAIL_COND_V_MSG(!game_manager.set_base_path(roots), FAILED, "Failed to set dataloader roots!");
	return OK;
}

godot::Error GameSingleton::load_defines_compatibility_mode(PackedStringArray const& mods) {
	godot::Error err = OK;
	auto add_message = std::bind_front(&LoadLocalisation::add_message, LoadLocalisation::get_singleton());

	ERR_FAIL_COND_V_MSG(!game_manager.load_mod_descriptors(), FAILED, "Failed to load mod descriptors!");

	memory::vector<memory::string> std_mods;
	std_mods.reserve(mods.size());
	for (String const& mod : mods) {
		std_mods.emplace_back(convert_to<std::string>(mod));
	}

	ERR_FAIL_COND_V_MSG(!game_manager.load_mods(std_mods), FAILED, "Loading mods failed.");

	if (!game_manager.load_definitions(add_message)) {
		UtilityFunctions::push_error("Failed to load defines!");
		err = FAILED;
	}

	if (_load_terrain_variants() != OK) {
		UtilityFunctions::push_error("Failed to load terrain variants!");
		err = FAILED;
	}
	if (_load_flag_sheet() != OK) {
		UtilityFunctions::push_error("Failed to load flag sheet!");
		err = FAILED;
	}
	if (_load_map_images() != OK) {
		UtilityFunctions::push_error("Failed to load map images!");
		err = FAILED;
	}

	AssetManager* asset_manager = AssetManager::get_singleton();
	if (asset_manager == nullptr || asset_manager->preload_textures() != OK) {
		UtilityFunctions::push_error("Failed to preload assets!");
		err = FAILED;
	}

	return err;
}

String GameSingleton::search_for_game_path(String const& hint_path) {
	return convert_to<String>(Dataloader::search_for_game_path(convert_to<std::string>(hint_path)).string());
}

String GameSingleton::lookup_file_path(String const& path) const {
	return convert_to<String>(get_dataloader().lookup_file(convert_to<std::string>(path)).string());
}
