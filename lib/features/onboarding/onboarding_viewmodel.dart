import 'package:flutter/material.dart';

import '../../data/repositories/onboarding_repository.dart';

export '../../data/repositories/onboarding_repository.dart'
    show OnboardingRepository, onboardingRepositoryProvider;

/// Una página de la guía.
typedef OnboardingPage = ({IconData icon, String title, String text});

class OnboardingLogic {
  OnboardingLogic._();

  /// Guía corta de 3 páginas. El aviso de YouTube ya no va aquí: se explica
  /// la primera vez que de verdad pasa.
  static List<OnboardingPage> pages(OnboardingRepository r) => [
        (
          icon: Icons.home_rounded,
          title: 'Te damos la bienvenida a ${r.appName}',
          text:
              'Arriba tienes tus accesos rápidos y Tu mix, armado con lo que más escuchas: un toque y suena. Debajo, tus mixes del día, lo último que oíste y los próximos conciertos.',
        ),
        (
          icon: Icons.search_rounded,
          title: 'Buscar',
          text:
              'Busca por artista o canción, explora por género, arma un Mix de artista o sintoniza radio en vivo.',
        ),
        (
          icon: Icons.auto_awesome_rounded,
          title: 'Asistente',
          text:
              'Elige un ánimo o escribe lo que quieres, por ejemplo «${r.general ? 'salsa para una tarde con amigos' : 'rock para estudiar de noche'}», y el asistente arma la lista. Tus favoritas y listas quedan en Mi música.',
        ),
      ];
}
