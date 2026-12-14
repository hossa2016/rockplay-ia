import 'package:flutter/material.dart';

import '../models/mix_def.dart';
import '../theme/app_theme.dart';

/// Catálogo del modo Solo rock: mixes por género y por ánimo, artistas de
/// más por mix y mixes vecinos. El de Todos los géneros está en
/// general_catalog.dart; se elige uno u otro en mode_catalog.dart.
class RockCatalog {
  RockCatalog._();

  static List<MixDef> get genre => [
    MixDef('Rock clásico', '70s', Icons.album_rounded,
        AppPalettes.amber, [
      'Led Zeppelin', 'Deep Purple', 'Pink Floyd', 'Queen',
      'The Rolling Stones', 'Black Sabbath', 'The Who', 'Lynyrd Skynyrd',
    ]),
    MixDef('Rock 80s', 'Himnos y guitarras', Icons.bolt_rounded,
        AppPalettes.fire, [
      "Guns N' Roses", 'AC/DC', 'Bon Jovi', 'Def Leppard', 'Van Halen',
      'Scorpions', 'Journey', 'Europe',
    ]),
    MixDef('Grunge y 90s', 'Camisas de franela', Icons.grain_rounded,
        AppPalettes.brass, [
      'Nirvana', 'Pearl Jam', 'Soundgarden', 'Alice In Chains',
      'Stone Temple Pilots', 'Foo Fighters', 'Red Hot Chili Peppers',
      'Green Day',
    ]),
    MixDef('Alternativo 2000s', 'Nu metal y emo', Icons.graphic_eq_rounded,
        AppPalettes.graphite, [
      'Linkin Park', 'Green Day', 'Fall Out Boy', 'My Chemical Romance',
      'The Killers', 'Muse', 'Paramore', 'Evanescence',
    ]),
    MixDef('Heavy metal', 'Pesado', Icons.local_fire_department_rounded,
        AppPalettes.wine, [
      'Metallica', 'Iron Maiden', 'Megadeth', 'Judas Priest', 'Slayer',
      'Pantera', 'Dio', 'Motörhead',
    ]),
    MixDef('Punk rock', 'Rápido y directo', Icons.flash_on_rounded,
        AppPalettes.rust, [
      'Ramones', 'The Clash', 'Sex Pistols', 'Blink-182', 'Sum 41',
      'Rancid', 'The Offspring', 'Bad Religion',
    ]),
    MixDef('Rock en español', 'Clásicos', Icons.language_rounded,
        AppPalettes.burgundy, [
      'Soda Stereo', 'Maná', 'Enanitos Verdes', 'Caifanes',
      'Héroes del Silencio', 'Los Prisioneros', 'Fito Páez', 'La Ley',
    ]),
    MixDef('Baladas rock', 'Para cantar', Icons.favorite_rounded,
        AppPalettes.fire, [
      'Scorpions', 'Bon Jovi', 'Aerosmith', "Guns N' Roses", 'Extreme',
      'Journey', 'Heart', 'Whitesnake',
    ]),
    MixDef('Hard rock', 'Riffs', Icons.music_note_rounded,
        AppPalettes.amber, [
      'AC/DC', 'Aerosmith', 'Kiss', 'Whitesnake', 'Mötley Crüe',
      'Foreigner', 'Van Halen', 'Deep Purple',
    ]),
    MixDef('Indie y brit', 'Guitarras claras', Icons.wb_twilight_rounded,
        AppPalettes.steel, [
      'Arctic Monkeys', 'The Strokes', 'Radiohead', 'Coldplay', 'Oasis',
      'Blur', 'Franz Ferdinand', 'Kings of Leon',
    ]),
  ];

  static List<MixDef> get mood => [
    MixDef('Energía', 'Sube el volumen', Icons.bolt_rounded,
        AppPalettes.fire, [
      'Rage Against the Machine', 'Metallica', 'Linkin Park',
      'System of a Down', 'Slipknot', 'Disturbed', 'Pantera', 'Papa Roach',
    ]),
    MixDef('Para entrenar', 'Sin pausa', Icons.fitness_center_rounded,
        AppPalettes.rust, [
      'Disturbed', 'Godsmack', 'Five Finger Death Punch', 'Shinedown',
      'Breaking Benjamin', 'Avenged Sevenfold', 'Trivium', 'Rammstein',
    ]),
    MixDef('Para manejar', 'Carretera', Icons.directions_car_rounded,
        AppPalettes.steel, [
      'Tom Petty', 'Foo Fighters', 'Queen', 'AC/DC',
      'Creedence Clearwater Revival', 'Eagles', 'Bruce Springsteen',
      'Red Hot Chili Peppers',
    ]),
    MixDef('Tranquilo', 'Bajando revoluciones', Icons.nightlight_round,
        AppPalettes.graphite, [
      'Pink Floyd', 'Radiohead', 'Coldplay', 'The Cranberries',
      'Snow Patrol', 'Oasis', 'Eagles', 'Evanescence',
    ]),
    MixDef('Nostalgia', 'Los de siempre', Icons.history_rounded,
        AppPalettes.amber, [
      'Bon Jovi', 'Queen', "Guns N' Roses", 'Journey', 'Europe',
      'Scorpions', 'Aerosmith', 'Def Leppard',
    ]),
  ];

  /// Artistas adicionales por mix: se elige al azar entre todos cada vez.
  static const Map<String, List<String>> extra = {
    'Rock clásico': ['Cream', 'Jimi Hendrix', 'The Doors', 'Creedence Clearwater Revival', 'Santana', 'Eagles', 'Kansas', 'Boston'],
    'Rock 80s': ['Dire Straits', 'Twisted Sister', 'Poison', 'Whitesnake', 'Foreigner', 'Toto', 'Survivor', 'Kiss'],
    'Grunge y 90s': ['Bush', 'Live', 'Collective Soul', 'Soul Asylum', 'Hole', 'The Smashing Pumpkins', 'Rage Against the Machine', 'Candlebox'],
    'Alternativo 2000s': ['Three Days Grace', 'Breaking Benjamin', 'Nickelback', 'Hoobastank', 'Simple Plan', '30 Seconds to Mars', 'Panic! at the Disco', 'Good Charlotte'],
    'Heavy metal': ['Sepultura', 'Anthrax', 'Testament', 'Ozzy Osbourne', 'Dream Theater', 'Accept', 'Helloween', 'Black Label Society'],
    'Punk rock': ['Green Day', 'Social Distortion', 'NOFX', 'Pennywise', 'Descendents', 'Dead Kennedys', 'Simple Plan', 'Good Charlotte'],
    'Rock en español': ['Café Tacvba', 'Los Fabulosos Cadillacs', 'Zoé', 'Molotov', 'Hombres G', 'Bunbury', 'Charly García', 'Gustavo Cerati', 'Andrés Calamaro', 'Divididos', 'Los Auténticos Decadentes'],
    'Baladas rock': ['Mr. Big', 'Cinderella', 'Poison', 'Skid Row', 'Chicago', 'Bryan Adams', 'Foreigner', 'REO Speedwagon'],
    'Hard rock': ["Guns N' Roses", 'Bad Company', 'Thin Lizzy', 'Rainbow', 'Skid Row', 'Ratt', 'Dokken', 'Cinderella'],
    'Indie y brit': ['The Killers', 'Vampire Weekend', 'Tame Impala', 'Interpol', 'Pixies', 'The Smiths', 'Placebo', 'Keane', 'Snow Patrol'],
    'Energía': ['Korn', 'Limp Bizkit', 'Rammstein', 'Megadeth', 'Sepultura', 'Static-X', 'Mudvayne', 'Metallica'],
    'Para entrenar': ['Metallica', 'Korn', 'Limp Bizkit', 'Rob Zombie', 'Bullet for My Valentine', 'Sevendust', 'Seether', 'Three Days Grace'],
    'Para manejar': ['Dire Straits', 'ZZ Top', 'Bob Seger', 'Lynyrd Skynyrd', 'Fleetwood Mac', 'The Black Keys', 'Kings of Leon', 'Aerosmith'],
    'Tranquilo': ['Pearl Jam', 'Nirvana', 'Fleetwood Mac', 'Dire Straits', 'Keane', 'The Verve', 'Travis', 'Lifehouse'],
    'Nostalgia': ['Kiss', 'Whitesnake', 'Poison', 'Mötley Crüe', 'Skid Row', 'Twisted Sister', 'Cinderella', 'Foreigner'],
  };

  /// Artistas de otros mixes parecidos, para completar hasta ~100.
  static const Map<String, List<String>> neighbors = {
    'Rock clásico': ['Hard rock', 'Rock 80s', 'Nostalgia'],
    'Rock 80s': ['Hard rock', 'Baladas rock', 'Nostalgia', 'Rock clásico'],
    'Grunge y 90s': ['Alternativo 2000s', 'Punk rock', 'Indie y brit'],
    'Alternativo 2000s': ['Grunge y 90s', 'Punk rock', 'Indie y brit'],
    'Heavy metal': ['Hard rock', 'Energía', 'Para entrenar'],
    'Punk rock': ['Alternativo 2000s', 'Grunge y 90s'],
    'Rock en español': [],
    'Baladas rock': ['Rock 80s', 'Hard rock', 'Tranquilo'],
    'Hard rock': ['Rock 80s', 'Rock clásico', 'Heavy metal'],
    'Indie y brit': ['Alternativo 2000s', 'Grunge y 90s', 'Tranquilo'],
    'Energía': ['Heavy metal', 'Alternativo 2000s', 'Punk rock', 'Hard rock'],
    'Para entrenar': ['Heavy metal', 'Energía', 'Alternativo 2000s', 'Hard rock'],
    'Para manejar': ['Rock clásico', 'Hard rock', 'Rock 80s', 'Grunge y 90s'],
    'Tranquilo': ['Baladas rock', 'Indie y brit', 'Grunge y 90s', 'Rock clásico'],
    'Nostalgia': ['Rock clásico', 'Rock 80s', 'Hard rock', 'Baladas rock'],
  };

  /// Más rock en español (para llegar a ~100 sin mezclar otros idiomas).
  static const List<String> esExtra = [
    'Los Rodríguez', 'Attaque 77', 'Los Piojos', 'Patricio Rey y sus Redonditos de Ricota',
    'Babasónicos', 'Intoxicados', 'La Renga', 'Vicentico', 'Los Pericos', 'Árbol',
    'Jaguares', 'El Tri', 'Mägo de Oz', 'Barón Rojo', 'Rosendo', 'Extremoduro',
    'Platero y Tú', 'Los Suaves', 'Fito y Fitipaldis', 'Leiva', 'Vetusta Morla',
    'Love of Lesbian', 'Sôber', 'Obús', 'Aterciopelados', 'Kraken', 'Don Tetto',
    'Diamante Eléctrico', 'Los Bunkers', 'Los Tres', 'Lucybell', 'Chancho en Piedra',
    'Maldita Vecindad', 'Enjambre', 'Panteón Rococó', 'Moderatto', 'Almafuerte',
    'Hermética', 'Sumo', 'Los Violadores', 'Virus', 'Pappo', 'Vox Dei',
    'Luis Alberto Spinetta', 'Las Pelotas', 'Bersuit Vergarabat', 'Cuarteto de Nos',
    'No Te Va Gustar', 'La Vela Puerca', 'Ratones Paranoicos', 'Los Abuelos de la Nada',
    'Miguel Mateos', 'Radio Futura', 'Nacha Pop', 'Los Secretos', 'Mecano',
  ];

  /// Artistas de arranque (cuando aún hay pocos datos).
  static const List<String> seeds = ['Metallica', 'Linkin Park', 'Nirvana',
      'Queen', 'AC/DC', 'Foo Fighters', "Guns N' Roses", 'Soda Stereo'];
}
