import 'dart:async';
import 'package:flutter/material.dart';
import '../../config/app_theme.dart';

enum TipoSplashApp {
  basico,          // Estilo 1: Aparición suave con indicador circular
  telonEjecutivo,  // Estilo 2: Fondo Vinotinto/Primario con destello dorado y barra progresiva
  entradaCascada,  // Estilo 3: Logo deslizando + línea dorada + eslogan escalonado
  pulsoDegradado,  // Estilo 4: Degradado radial marfil/dorado con latido suave
}

class SplashScreen extends StatefulWidget {
  final Widget siguientePantalla;
  const SplashScreen({super.key, required this.siguientePantalla});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with TickerProviderStateMixin {
  // 👇 CAMBIA SOLO ESTA PALABRA PARA PROBAR CADA EFECTO:
  // Opciones: TipoSplashApp.basico | TipoSplashApp.telonEjecutivo | TipoSplashApp.entradaCascada | TipoSplashApp.pulsoDegradado
  static const TipoSplashApp tipoSplashActivo = TipoSplashApp.telonEjecutivo;

  late final AnimationController _mainController;
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();

    _mainController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1800),
    )..forward();

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 950),
    )..repeat(reverse: true);

    Timer(const Duration(milliseconds: 2600), () {
      if (mounted) {
        Navigator.of(context).pushReplacement(
          PageRouteBuilder(
            transitionDuration: const Duration(milliseconds: 500),
            pageBuilder: (_, __, ___) => widget.siguientePantalla,
            transitionsBuilder: (_, animation, __, child) =>
                FadeTransition(opacity: animation, child: child),
          ),
        );
      }
    });
  }

  @override
  void dispose() {
    _mainController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  // --- ESTILO 1: BÁSICO ---
  Widget _buildBasico() {
    final fade = CurvedAnimation(parent: _mainController, curve: Curves.easeIn);
    final scale = Tween<double>(begin: 0.88, end: 1.0).animate(
      CurvedAnimation(parent: _mainController, curve: Curves.easeOutBack),
    );

    return Center(
      child: FadeTransition(
        opacity: fade,
        child: ScaleTransition(
          scale: scale,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset('assets/images/logo.png', width: 280, fit: BoxFit.contain, filterQuality: FilterQuality.medium),
              const SizedBox(height: 28),
              SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(strokeWidth: 2.5, color: AppColors.primario),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // --- ESTILO 2: TELÓN EJECUTIVO (FONDO PRIMARIO CON DESTELLO DORADO) ---
  Widget _buildTelonEjecutivo() {
    final fade = CurvedAnimation(parent: _mainController, curve: const Interval(0.0, 0.5, curve: Curves.easeOut));
    final progreso = CurvedAnimation(parent: _mainController, curve: const Interval(0.2, 1.0, curve: Curves.easeInOut));

    return Container(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: Alignment.center,
          radius: 0.9,
          colors: [
            AppColors.secundario.withValues(alpha: 0.25),
            AppColors.primario,
          ],
        ),
      ),
      child: Center(
        child: FadeTransition(
          opacity: fade,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset(
                'assets/images/logo.png',
                width: 250,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.medium,
              ),
              // Tarjeta luminosa suave para que el logo oscuro luzca nítido sobre el fondo ejecutivo
             // Container(
               // padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
               // decoration: BoxDecoration(
               //   color: Colors.white.withValues(alpha: 0.96),
               //   borderRadius: BorderRadius.circular(20),
               //   boxShadow: [
               //     BoxShadow(
               //       color: AppColors.secundario.withValues(alpha: 0.35),
               //       blurRadius: 28,
               //       spreadRadius: 2,
               //     ),
               //   ],
               // ),
               // child: Image.asset('assets/images/logo.png', width: 250, fit: BoxFit.contain, filterQuality: FilterQuality.medium),
             // ),
              const SizedBox(height: 32),
              SizedBox(
                width: 180,
                child: AnimatedBuilder(
                  animation: progreso,
                  builder: (_, __) => LinearProgressIndicator(
                    value: progreso.value,
                    minHeight: 3.5,
                    borderRadius: BorderRadius.circular(4),
                    color: AppColors.secundario,
                    backgroundColor: Colors.white.withValues(alpha: 0.2),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // --- ESTILO 3: ENTRADA EN CASCADA ---
  Widget _buildEntradaCascada() {
    final logoFade = CurvedAnimation(parent: _mainController, curve: const Interval(0.0, 0.45, curve: Curves.easeOut));
    final logoSlide = Tween<Offset>(begin: const Offset(0, 0.15), end: Offset.zero).animate(logoFade);

    final lineaWidth = Tween<double>(begin: 0.0, end: 180.0).animate(
      CurvedAnimation(parent: _mainController, curve: const Interval(0.35, 0.75, curve: Curves.easeInOutCubic)),
    );

    final textoFade = CurvedAnimation(parent: _mainController, curve: const Interval(0.60, 1.0, curve: Curves.easeIn));

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FadeTransition(
              opacity: logoFade,
              child: SlideTransition(
                position: logoSlide,
                child: Image.asset('assets/images/logo.png', width: 290, fit: BoxFit.contain, filterQuality: FilterQuality.medium),
              ),
            ),
            const SizedBox(height: 18),
            AnimatedBuilder(
              animation: lineaWidth,
              builder: (_, __) => Container(
                height: 2.5,
                width: lineaWidth.value,
                decoration: BoxDecoration(
                  color: AppColors.secundario,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            FadeTransition(
              opacity: textoFade,
              child: Text(
                'ORIENTACIÓN JURÍDICA INTELIGENTE',
                style: TextStyle(
                  fontSize: 12,
                  letterSpacing: 2.2,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primario,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --- ESTILO 4: PULSO / LATIDO SUAVE CON DEGRADADO ---
  Widget _buildPulsoDegradado() {
    final latido = Tween<double>(begin: 0.96, end: 1.04).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    return Container(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: Alignment.center,
          radius: 0.95,
          colors: [
            Colors.white,
            AppColors.secundario.withValues(alpha: 0.14),
            AppColors.fondo,
          ],
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ScaleTransition(
              scale: latido,
              child: Image.asset('assets/images/logo.png', width: 285, fit: BoxFit.contain, filterQuality: FilterQuality.medium),
            ),
            const SizedBox(height: 32),
            SizedBox(
              width: 140,
              child: LinearProgressIndicator(
                minHeight: 3,
                borderRadius: BorderRadius.circular(4),
                color: AppColors.secundario,
                backgroundColor: AppColors.primario.withValues(alpha: 0.15),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget contenido;
    switch (tipoSplashActivo) {
      case TipoSplashApp.basico:
        contenido = _buildBasico();
        break;
      case TipoSplashApp.telonEjecutivo:
        contenido = _buildTelonEjecutivo();
        break;
      case TipoSplashApp.entradaCascada:
        contenido = _buildEntradaCascada();
        break;
      case TipoSplashApp.pulsoDegradado:
        contenido = _buildPulsoDegradado();
        break;
    }

    return Scaffold(
      backgroundColor: tipoSplashActivo == TipoSplashApp.telonEjecutivo ? AppColors.primario : AppColors.fondo,
      body: contenido,
    );
  }
}
