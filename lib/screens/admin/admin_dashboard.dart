import 'package:flutter/material.dart';
import '../../main.dart';
import 'admin_categorias_tab.dart';
import 'admin_abogados_tab.dart';
import 'admin_disponibilidad_tab.dart';
import 'admin_base_legal_tab.dart';

class AdminDashboard extends StatefulWidget {
  const AdminDashboard({super.key});

  @override
  State<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends State<AdminDashboard> {
  int _indiceActual = 0;

  final List<Widget> _pestanas = const [
    AdminCategoriasTab(),
    AdminAbogadosTab(),
    AdminDisponibilidadTab(),
    AdminBaseLegalTab(),
  ];

  final List<String> _titulos = const [
    'Categorías y Tarifas',
    'Catálogo de Abogados',
    'Disponibilidad y Horarios',
    'Base Legal IA',
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text('Admin · ${_titulos[_indiceActual]}'),
        backgroundColor: const Color(0xFF1B365D),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Cerrar sesión',
            onPressed: () => supabase.auth.signOut(),
          ),
        ],
      ),
      body: _pestanas[_indiceActual],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _indiceActual,
        onDestinationSelected: (index) => setState(() => _indiceActual = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.price_change_outlined),
            selectedIcon: Icon(Icons.price_change),
            label: 'Tarifas',
          ),
          NavigationDestination(
            icon: Icon(Icons.gavel_outlined),
            selectedIcon: Icon(Icons.gavel),
            label: 'Abogados',
          ),
          NavigationDestination(
            icon: Icon(Icons.calendar_month_outlined),
            selectedIcon: Icon(Icons.calendar_month),
            label: 'Horarios',
          ),
          NavigationDestination(
            icon: Icon(Icons.menu_book_outlined), 
            selectedIcon: Icon(Icons.menu_book), 
            label: 'Base Legal'
          ),  
        ],
      ),
    );
  }
}
