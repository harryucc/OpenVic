#pragma once

namespace godot {
	struct String;
}

namespace OpenVic {
	struct CountryInstance;
	struct GUIIcon;
	struct GUIMaskedFlagButton;
	struct GUILabel;
	class GUINode;

	struct ScoreOverview {
	private:
		GUIMaskedFlagButton& flag_button;
		GUIIcon& flag_icon;
		GUILabel& name_label;
		GUILabel& rank_label;
		GUILabel& prestige_label;
		GUILabel& prestige_rank_label;
		GUILabel& industrial_score_label;
		GUILabel& industrial_rank_label;
		GUILabel& military_score_label;
		GUILabel& military_rank_label;
		GUILabel& colonial_power_label;

		godot::String generate_prestige_tooltip(CountryInstance& country);
		godot::String generate_industrial_tooltip(CountryInstance& country);
		godot::String generate_military_tooltip(CountryInstance& country);

	public:
		ScoreOverview(GUINode const& parent);
		void update();
	};
}
