shader_type canvas_item;
render_mode blend_mix, unshaded;
// GOLPE CON POLVO: al chocar dos canicas.
//  - cuñas blancas de impacto que salen HACIA ATRÁS del golpe (dir = de dónde venía la que pegó)
//  - corona de polvo alrededor (como salpicadura de agua pero de tierra): sube en picos, se rompe en bolitas y cae
// El quad va centrado en el punto de choque. dir va en pantalla (y hacia abajo).
#include "res://assets/shaders/vfx/vfx_golpe_polvo.gdshaderinc"

void fragment() {
	vec2 p = (UV - 0.5) * 2.0;
	COLOR = golpe_color(p, progress, fwidth(p.x) * 2.2);
}
