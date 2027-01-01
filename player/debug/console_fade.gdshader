// Makes the console text more transparent towards the bottom of the panel.
// It works on the label's own coordinates, so the fade stays in place while
// the text scrolls underneath it.
shader_type canvas_item;

uniform float height = 400.0;                              // label height, pixels
uniform float fade_start : hint_range(0.0, 1.0) = 0.25;    // 0 = top, 1 = bottom
uniform float bottom_alpha : hint_range(0.0, 1.0) = 0.05;  // opacity at the bottom

varying float local_y;   // how far below the label's top this pixel is

void vertex() {
	local_y = VERTEX.y;
}

void fragment() {
	float amount = smoothstep(fade_start, 1.0, local_y / height);
	COLOR.a *= mix(1.0, bottom_alpha, amount);
}
