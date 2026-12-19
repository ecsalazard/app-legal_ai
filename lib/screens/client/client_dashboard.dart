import 'package:flutter/material.dart';
import '../../config/app_theme.dart';
import '../shared/mi_perfil_screen.dart';
import 'client_abogados_tab.dart';
import 'client_casos_tab.dart';
import 'client_citas_tab.dart';

class ClientDashboard extends StatefulWidget {
  const ClientDashboard({super.key});

  @override
  State<ClientDashboard> createState() => _ClientDashboardState();
}

class _ClientDashboardState extends State<ClientDashboard> {
  int _indiceActual = 0;

  final List<Widget> _pestanas = const [
    ClientCasosTab(),
    ClientCitasTab(),
    ClientAbogadosTab(),
  ];

  final List<String> _titulos = const [
    'Mis Consultas IA',
    'Mis Citas',
    'Directorio de Abogados',
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_titulos[_indiceActual]),
        backgroundColor: AppColors.primario,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.account_circle, size: 28),
            tooltip: 'Mi Perfil',
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => Scaffold(
                    appBar: AppBar(
                      title: const Text('Mi Perfil'),
                      backgroundColor: AppColors.primario,
                      foregroundColor: Colors.white,
                    ),
                    body: const MiPerfilWidget(mostrarOpcionesCliente: true),
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: _pestanas[_indiceActual],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _indiceActual,
        onDestinationSelected: (index) => setState(() => _indiceActual = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.chat_bubble_outline),
            selectedIcon: Icon(Icons.chat_bubble),
            label: 'Consultas IA',
          ),
          NavigationDestination(
            icon: Icon(Icons.calendar_today_outlined),
            selectedIcon: Icon(Icons.calendar_today),
            label: 'Mis Citas',
          ),
          NavigationDestination(
            icon: Icon(Icons.gavel_outlined),
            selectedIcon: Icon(Icons.gavel),
            label: 'Abogados',
          ),
        ],
      ),
    );
  }
}
