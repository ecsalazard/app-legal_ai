import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../main.dart';
import '../shared/mi_perfil_screen.dart';
import 'admin_analitica_crm_tab.dart';
import 'admin_pagos_tab.dart';
import 'admin_categorias_tab.dart';
import 'admin_abogados_tab.dart';
import 'admin_disponibilidad_tab.dart';
import 'admin_base_legal_tab.dart';
import 'admin_soporte_usuarios_tab.dart';
import '../../config/app_theme.dart';

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key});

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  int _indiceActual = 0;
  int _pagosPendientesCount = 0;
  int _ticketsAbiertosCount = 0;
  RealtimeChannel? _canalAlertas;

  final List<Widget> _pestanas = const [
    AdminAnaliticaCrmTab(),
    AdminPagosTab(),
    AdminCategoriasTab(),
    AdminAbogadosTab(),
    AdminDisponibilidadTab(),
    AdminBaseLegalTab(),
    AdminSoporteUsuariosTab(),
  ];

  final List<String> _titulos = const [
    'Analítica y CRM',
    'Validación de Pagos',
    'Tarifas y Config.',
    'Abogados',
    'Horarios',
    'Base Legal IA',
    'Soporte y Usuarios',
  ];

  @override
  void initState() {
    super.initState();
    _contarPendientes();
    _suscribirAlertasEnVivo();
  }

  @override
  void dispose() {
    if (_canalAlertas != null) {
      supabase.removeChannel(_canalAlertas!);
    }
    super.dispose();
  }

  Future<void> _contarPendientes() async {
    try {
      final resPagos = await supabase.from('pagos').select('id').eq('estado', 'pendiente_validacion');
      final resTickets = await supabase.from('tickets_soporte').select('id').eq('estado', 'abierto');
      if (mounted) {
        setState(() {
          _pagosPendientesCount = (resPagos as List).length;
          _ticketsAbiertosCount = (resTickets as List).length;
        });
      }
    } catch (_) {}
  }

  void _suscribirAlertasEnVivo() {
    _canalAlertas = supabase.channel('admin-alertas-en-vivo')
      ..onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'pagos',
        callback: (payload) {
          _contarPendientes();
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: const Text('🔔 ¡Nuevo reporte de pago recibido! Pendiente por validar.'),
                backgroundColor: Colors.orange.shade800,
                duration: const Duration(seconds: 4),
                action: SnackBarAction(
                  label: 'Ver Pagos',
                  textColor: Colors.white,
                  onPressed: () {
                    ScaffoldMessenger.of(context).hideCurrentSnackBar();
                    setState(() => _indiceActual = 1);
                  },
                ),
              ),
            );
          }
        },
      )
      ..onPostgresChanges(
        event: PostgresChangeEvent.insert,
        schema: 'public',
        table: 'tickets_soporte',
        callback: (payload) {
          _contarPendientes();
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: const Text('🆘 ¡Nueva solicitud de ayuda recibida en Soporte!'),
                backgroundColor: Colors.red.shade700,
                duration: const Duration(seconds: 4),
                action: SnackBarAction(
                  label: 'Ver Ticket',
                  textColor: Colors.white,
                  onPressed: () {
                    ScaffoldMessenger.of(context).hideCurrentSnackBar();
                    setState(() => _indiceActual = 6);
                  },
                ),
              ),
            );
          }
        },
      )
      ..subscribe();
  }

  void _abrirMiPerfilAdmin() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(
          appBar: AppBar(
            title: const Text('Mi Perfil de Administrador'),
            backgroundColor: AppColors.primario,
            foregroundColor: Colors.white,
          ),
          body: const MiPerfilWidget(mostrarOpcionesCliente: false),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Admin · ${_titulos[_indiceActual]}'),
        backgroundColor: AppColors.primario,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.account_circle),
            tooltip: 'Editar Mi Perfil',
            onPressed: _abrirMiPerfilAdmin,
          ),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Cerrar sesión',
            onPressed: () {
              ScaffoldMessenger.of(context).clearSnackBars();
              supabase.auth.signOut();
            },
          ),
        ],
      ),
      body: _pestanas[_indiceActual],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _indiceActual,
        onDestinationSelected: (index) {
          if (index == 1 || index == 6) {
            ScaffoldMessenger.of(context).clearSnackBars();
          }
          setState(() => _indiceActual = index);
          _contarPendientes();
        },
        destinations: [
          const NavigationDestination(icon: Icon(Icons.analytics_outlined), selectedIcon: Icon(Icons.analytics), label: 'Analítica'),
          NavigationDestination(
            icon: Badge(isLabelVisible: _pagosPendientesCount > 0, label: Text('$_pagosPendientesCount'), child: const Icon(Icons.payments_outlined)),
            selectedIcon: Badge(isLabelVisible: _pagosPendientesCount > 0, label: Text('$_pagosPendientesCount'), child: const Icon(Icons.payments)),
            label: 'Pagos',
          ),
          const NavigationDestination(icon: Icon(Icons.price_change_outlined), selectedIcon: Icon(Icons.price_change), label: 'Tarifas'),
          const NavigationDestination(icon: Icon(Icons.gavel_outlined), selectedIcon: Icon(Icons.gavel), label: 'Abogados'),
          const NavigationDestination(icon: Icon(Icons.calendar_month_outlined), selectedIcon: Icon(Icons.calendar_month), label: 'Horarios'),
          const NavigationDestination(icon: Icon(Icons.menu_book_outlined), selectedIcon: Icon(Icons.menu_book), label: 'Base Legal'),
          NavigationDestination(
            icon: Badge(isLabelVisible: _ticketsAbiertosCount > 0, label: Text('$_ticketsAbiertosCount'), child: const Icon(Icons.support_agent_outlined)),
            selectedIcon: Badge(isLabelVisible: _ticketsAbiertosCount > 0, label: Text('$_ticketsAbiertosCount'), child: const Icon(Icons.support_agent)),
            label: 'Soporte',
          ),
        ],
      ),
    );
  }
}
