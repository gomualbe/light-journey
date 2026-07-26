// ============================================================================
//  silhouette.gdshader  —  "Light Journey"
//  Trasforma una sprite in una SILHOUETTE piena del colore "tinta", mantenendo
//  la sua forma (l'alpha originale).
//    Personaggio → tinta BIANCA  (l'essere di luce che risalta nel buio).
//    Nemici      → tinta SCURA   (ombre del Re delle Ombre).
//  Un solo shader per entrambi: cambi solo il parametro "tinta" per istanza.
// ============================================================================
shader_type canvas_item;

// source_color = Godot mostra un color-picker per questo uniform nell'Inspector.
uniform vec4 tinta : source_color = vec4(1.0, 1.0, 1.0, 1.0);

// Quanto sostituire il colore originale: 0 = sprite invariata, 1 = tinta piena.
// Valori intermedi danno una tinta parziale (utile per lampeggi al colpo).
uniform float forza : hint_range(0.0, 1.0) = 1.0;

// Luminosità globale della silhouette. Il Player la lega alla luce residua:
// piena = 1 (bianco pieno), bassa = si affievolisce verso il buio.
uniform float luminosita : hint_range(0.0, 2.0) = 1.0;

void fragment() {
	vec4 tex = texture(TEXTURE, UV);            // colore originale del pixel
	vec3 col = mix(tex.rgb, tinta.rgb, forza);  // fondo verso la tinta
	COLOR = vec4(col * luminosita, tex.a);      // scalo la luminosità, mantengo l'alpha
}
