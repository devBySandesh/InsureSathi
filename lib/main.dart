import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

const _appName = 'InsureSathi';

void main() => runApp(const InsureSathiApp());

class InsureSathiApp extends StatelessWidget {
  const InsureSathiApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: _appName,
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: const Color(0xFF164E63)),
      home: const SignInScreen(),
    );
  }
}

class SignInScreen extends StatelessWidget {
  const SignInScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SvgPicture.asset(
              'assets/icons/app_icon.svg',
              width: 32,
              height: 32,
              excludeFromSemantics: true,
            ),
            const SizedBox(width: 8),
            const Flexible(
              child: Text(_appName, overflow: TextOverflow.ellipsis),
            ),
          ],
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text('Welcome Back, ', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 24),
          const TextField(
            keyboardType: TextInputType.emailAddress,
            decoration: InputDecoration(
              labelText: 'Email',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 16),
          const TextField(
            obscureText: true,
            decoration: InputDecoration(
              labelText: 'Password',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const PortfolioScreen(),
                ),
              );
            },
            child: const Text('SIGN IN'),
          ),
        ],
      ),
    );
  }
}

class PortfolioScreen extends StatefulWidget {
  const PortfolioScreen({super.key});

  @override
  State<PortfolioScreen> createState() => _PortfolioScreenState();
}

class _PortfolioScreenState extends State<PortfolioScreen> {
  int _tab = 0;

  static const _titles = ['Upcoming Dues', 'Active', 'Drafts'];
  static const _emptyMessages = [
    'No premiums due in the next 15 days.',
    'No active policies yet.',
    'No saved drafts yet.',
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(_titles[_tab])),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(_emptyMessages[_tab], textAlign: TextAlign.center),
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (index) => setState(() => _tab = index),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.calendar_today_outlined),
            label: 'Upcoming Dues',
          ),
          NavigationDestination(
            icon: Icon(Icons.policy_outlined),
            label: 'Active',
          ),
          NavigationDestination(
            icon: Icon(Icons.edit_note),
            label: 'Drafts',
          ),
        ],
      ),
    );
  }
}
