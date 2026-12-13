part of '../eq_service.dart';

/// Curvas: lo que se manda al reproductor de YouTube, la interpolación de
/// bandas y las sugerencias por reglas. Separado de eq_service.dart solo
/// para ordenar: mismo código.
extension _EqCurves on EqService {

  /// Ganancias que se mandan al reproductor de YouTube. En el parlante del
  /// teléfono no se suben los graves (31–125 Hz): ese parlante no los puede
  /// sonar y subirlos solo distorsiona y obliga a bajar todo el volumen.
  List<double> get _embedGains {
    final g = List<double>.of(_eff);
    if (device == 'Parlante del teléfono' || device.isEmpty) {
      for (var i = 0; i < 3 && i < g.length; i++) {
        if (g[i] > 0) g[i] = 0;
      }
    }
    return g;
  }

  String _js() {
    final g = '[${_embedGains.map((e) => e.toStringAsFixed(1)).join(',')}]';
    return '''
(function(g,on){try{
 var f=document.querySelector('iframe'); if(!f) return 'sin-reproductor';
 var d=null; try{d=f.contentDocument;}catch(e){return 'bloqueado';}
 if(!d) return 'bloqueado';
 var v=d.querySelector('video'); if(!v) return 'sin-video';
 var w=window; var e=w.__rpeq;
 if(!e){ var AC=w.AudioContext||w.webkitAudioContext; if(!AC) return 'sin-webaudio';
   var ctx0; try{ ctx0=new AC({latencyHint:'playback'}); }catch(x){ ctx0=new AC(); }
   e={ctx:ctx0,v:null}; w.__rpeq=e; }
 if(e.ctx.state!=='running'){ e.ctx.resume(); if(!e.v) return 'esperando'; }
 if(e.v!==v){
   if(!on && !e.v) return 'apagado';
   var ctx=e.ctx; var src=ctx.createMediaElementSource(v);
   var pre=ctx.createGain();
   var fr=[31,62,125,250,500,1000,2000,4000,8000,16000];
   var fs=fr.map(function(x,i){var b=ctx.createBiquadFilter();
     b.type=i==0?'lowshelf':(i==fr.length-1?'highshelf':'peaking');
     b.frequency.value=x; b.Q.value=1.1; return b;});
   // Limitador al final: evita la distorsión de los refuerzos sin tener
   // que bajar todo el volumen (antes se bajaba hasta 6 dB).
   var lim=ctx.createDynamicsCompressor();
   lim.threshold.value=-1.5; lim.knee.value=0; lim.ratio.value=20;
   lim.attack.value=0.003; lim.release.value=0.25;
   src.connect(pre); var n=pre; fs.forEach(function(b){n.connect(b); n=b;}); n.connect(lim); lim.connect(ctx.destination);
   e.v=v; e.pre=pre; e.fs=fs; e.src=src; e.by=false;
 }
 var mx=0, flat=true; for(var i=0;i<10;i++){ var x=on?g[i]:0; e.fs[i].gain.value=x; if(x>mx) mx=x; if(Math.abs(x)>0.05) flat=false; }
 // Compensación suave (el limitador se encarga de los picos).
 e.pre.gain.value=Math.pow(10,-(mx*0.25)/20);
 // Plano o apagado: el audio va directo a la salida (los 10 filtros dejan
 // de calcular y se ahorra batería).
 if(flat && !e.by){ e.src.disconnect(); e.src.connect(e.ctx.destination); e.by=true; }
 else if(!flat && e.by){ e.src.disconnect(); e.src.connect(e.pre); e.by=false; }
 return on?(flat?'plano':'activo'):'apagado';
}catch(err){return 'error: '+err.message;}})($g,$enabled)''';
  }

  /// Interpola la curva de 10 bandas en escala logarítmica.
  double _gainAt(double hz) {
    final x = math.log(hz.clamp(31, 16000));
    for (var i = 0; i < EqService.freqs.length - 1; i++) {
      final a = math.log(EqService.freqs[i].toDouble());
      final b = math.log(EqService.freqs[i + 1].toDouble());
      if (x <= b) {
        final t = ((x - a) / (b - a)).clamp(0.0, 1.0);
        final e = _eff;
        return e[i] + (e[i + 1] - e[i]) * t;
      }
    }
    return _eff.last;
  }

  /// Con [known] = true devuelve null si no reconoce nada (para preguntar a la IA).
  EqSuggestion? _rules(Song s, {bool known = false}) {
    if (MusicModeService.general) return _rulesGeneral(s, known: known);
    return _rulesRock(s, known: known);
  }

  EqSuggestion? _rulesGeneral(Song s, {bool known = false}) {
    final t = s.title.toLowerCase();
    final a = s.artist.toLowerCase();
    if (t.contains('live') || t.contains('en vivo') || t.contains('directo')) {
      return const EqSuggestion('En vivo', 'Grabación en vivo: más aire y presencia de público.', 'Reglas');
    }
    if (t.contains('acoustic') || t.contains('acústic') || t.contains('acustic') || t.contains('unplugged')) {
      return const EqSuggestion('Acústico', 'Versión acústica: cuerdas y voz con más detalle.', 'Reglas');
    }
    for (final e in EqService._generalArtists.entries) {
      if (e.value.any((n) => a.contains(n))) {
        final why = {
          'Urbano': 'Bajos profundos y voz clara para el sonido urbano.',
          'Salsa': 'Metales y percusión al frente, con bajo firme.',
          'Acústico': 'Cuerdas, piano y voz con más detalle.',
          'Voces': 'La voz al frente, con medios claros.',
          'Graves': 'Más bajo y bombo para la electrónica.',
        }[e.key]!;
        return EqSuggestion(e.key, why, 'Reglas');
      }
    }
    if (known) return null;
    return const EqSuggestion('Pop', 'Voz presente y brillo suave, equilibrado para casi todo.', 'Reglas');
  }

  EqSuggestion? _rulesRock(Song s, {bool known = false}) {
    final t = s.title.toLowerCase();
    final a = s.artist.toLowerCase();
    if (t.contains('live') || t.contains('en vivo') || t.contains('directo')) {
      return const EqSuggestion('En vivo', 'Grabación en vivo: más aire y presencia de público.', 'Reglas');
    }
    if (t.contains('acoustic') || t.contains('acústic') || t.contains('acustic') || t.contains('unplugged')) {
      return const EqSuggestion('Acústico', 'Versión acústica: cuerdas y voz con más detalle.', 'Reglas');
    }
    for (final e in EqService._artists.entries) {
      if (e.value.any((n) => a.contains(n))) {
        final why = {
          'Metal': 'Guitarras con cuerpo y doble bombo bien marcado.',
          'Grunge': 'Guitarras gruesas y medios cálidos, típicos del grunge.',
          'Punk': 'Guitarras al frente y voces con más ataque.',
          'Clásico': 'Sonido equilibrado y cálido para rock clásico.',
        }[e.key]!;
        return EqSuggestion(e.key, why, 'Reglas');
      }
    }
    if (known) return null;
    return const EqSuggestion('Rock', 'Graves y agudos realzados, el sonido rock de siempre.', 'Reglas');
  }
}
