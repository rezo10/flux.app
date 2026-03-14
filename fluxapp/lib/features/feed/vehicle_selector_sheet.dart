import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import '../../supabase_client.dart';
import '../../theme.dart';
import '../../widgets/car_silhouette.dart';
import '../../widgets/spinning_flux_logo.dart';

class VehicleSelectorSheet extends StatefulWidget {
  const VehicleSelectorSheet({super.key});

  @override
  State<VehicleSelectorSheet> createState() => _VehicleSelectorSheetState();
}

class _VehicleSelectorSheetState extends State<VehicleSelectorSheet> {
  int _step = 0; // 0: Select Brand, 1: Select Model
  Map<String, dynamic>? _selectedBrand;
  List<Map<String, dynamic>> _brands = [];
  List<Map<String, dynamic>> _models = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchBrands();
  }

  Future<void> _fetchBrands() async {
    try {
      final res = await supabase
          .from('brands')
          .select()
          .order('name', ascending: true);
      if (mounted) {
        setState(() {
          _brands = List<Map<String, dynamic>>.from(res as List);
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Markalar yüklenemedi: $e';
          _loading = false;
        });
      }
    }
  }

  Future<void> _fetchModels(String brandId) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await supabase
          .from('models') // Canlı DB'deki gerçek tablo adı
          .select()
          .eq('brand_id', brandId)
          .order('name', ascending: true);
      if (mounted) {
        setState(() {
          _models = List<Map<String, dynamic>>.from(res as List);
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Modeller yüklenemedi: $e';
          _loading = false;
        });
      }
    }
  }

  void _onBrandSelect(Map<String, dynamic> brand) {
    setState(() {
      _selectedBrand = brand;
      _step = 1;
    });
    _fetchModels(brand['id'].toString());
  }

  void _onModelSelect(Map<String, dynamic> model) {
    Navigator.of(context).pop({
      'brand': _selectedBrand,
      'model': model,
    });
  }

  void _backToBrands() {
    setState(() {
      _step = 0;
      _selectedBrand = null;
      _models = [];
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: MediaQuery.of(context).size.height * 0.75,
      decoration: BoxDecoration(
        color: FluxColors.background,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        border: Border.all(color: Colors.white.withOpacity(0.08)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 12),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: FluxColors.textSecondary.withOpacity(0.3),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            child: Row(
              children: [
                if (_step == 1)
                  IconButton(
                    icon: const Icon(Icons.arrow_back_rounded, color: FluxColors.textPrimary),
                    onPressed: _backToBrands,
                  ),
                Expanded(
                  child: Text(
                    _step == 0 ? 'Marka Seçin' : '${_selectedBrand?['name']} Modeli',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: FluxColors.textPrimary,
                    ),
                    textAlign: _step == 1 ? TextAlign.left : TextAlign.center,
                  ),
                ),
                if (_step == 1) const SizedBox(width: 48),
              ],
            ),
          ),
          Divider(height: 1, color: Colors.white.withOpacity(0.08)),
          Expanded(
            child: _loading
                ? const Center(child: SpinningFluxLogo(size: 40))
                : _error != null
                    ? Center(child: Text(_error!, style: const TextStyle(color: FluxColors.error)))
                    : _step == 0
                        ? _buildBrandGrid()
                        : _buildModelGrid(),
          ),
        ],
      ),
    );
  }

  Widget _buildBrandGrid() {
    if (_brands.isEmpty) {
      return const Center(child: Text('Marka bulunamadı', style: TextStyle(color: Colors.white70)));
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 40),
      child: Wrap(
        alignment: WrapAlignment.center,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12.0,
        runSpacing: 16.0,
        children: _brands.map((brand) {
          final isSelected = _selectedBrand != null && _selectedBrand!['id'] == brand['id'];
          // Use the exact same pill logic as in the community tab
          return _BubblePill(
            label: brand['name'] ?? '',
            color: const Color(0xFF4A90E2), // Fixed matching blue color
            isSelected: isSelected,
            onTap: () => _onBrandSelect(brand),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildModelGrid() {
    if (_models.isEmpty) {
      return const Center(child: Text('Model bulunamadı', style: TextStyle(color: Colors.white70)));
    }
    return ListView.separated(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      itemCount: _models.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (context, index) {
        final model = _models[index];
        final brandName = _selectedBrand?['name'] ?? '';
        final logoUrl = _selectedBrand?['logo_url']?.toString();
        final ringColor = _ringColorForBrand(brandName);
        
        return InkWell(
          onTap: () => _onModelSelect(model),
          borderRadius: BorderRadius.circular(20),
          highlightColor: ringColor.withOpacity(0.1),
          splashColor: ringColor.withOpacity(0.2),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  const Color(0xFF1E2838).withOpacity(0.8),
                  const Color(0xFF131A26).withOpacity(0.9),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: Colors.white.withOpacity(0.08),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.2),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Row(
              children: [
                _PremiumLogoRing(
                  accentColor: ringColor,
                  size: 52,
                  child: Center(
                    child: CarSilhouette(
                      style: getCarStyleForBrand(brandName),
                      color: ringColor,
                      width: 32,
                      height: 12.8,
                    ),
                  ),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: Text(
                    model['name'] ?? '',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      fontSize: 17,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.05),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.chevron_right_rounded,
                    color: Colors.white.withOpacity(0.8),
                    size: 20,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _BubblePill extends StatelessWidget {
  final String label;
  final Color color;
  final bool isSelected;
  final VoidCallback onTap;

  const _BubblePill({
    required this.label,
    required this.color,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(50),
          color: const Color(0xFF0D1520).withOpacity(0.88),
          border: Border.all(
            color: color.withOpacity(isSelected ? 0.95 : 0.65),
            width: isSelected ? 2.0 : 1.4,
          ),
          boxShadow: [
            BoxShadow(
              color: color.withOpacity(isSelected ? 0.55 : 0.25),
              blurRadius: isSelected ? 18 : 10,
              spreadRadius: isSelected ? 2 : 0,
            ),
            BoxShadow(
              color: Colors.black.withOpacity(0.4),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Text(
          label,
          style: TextStyle(
            color: Colors.white.withOpacity(isSelected ? 1.0 : 0.9),
            fontSize: 13,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            letterSpacing: 0.5,
          ),
        ),
      ),
    );
  }
}

Color _ringColorForBrand(String brandName) {
  final upper = brandName.toUpperCase();
  if (upper.contains('TESLA')) return const Color(0xFFFF3B30); // Neon Red
  if (upper.contains('TOGG')) return const Color(0xFF00E5FF); // Neon Cyan
  if (upper.contains('BYD')) return const Color(0xFFFF9500); // Neon Orange
  if (upper.contains('CITROEN')) return const Color(0xFFE0E0E0);
  if (upper.contains('KIA')) return const Color(0xFF8AA3B8);
  if (upper.contains('HYUNDAI')) return const Color(0xFFA8B9C8);
  if (upper.contains('MINI')) return const Color(0xFFC0C7D1);
  if (upper.contains('MERCEDES')) return const Color(0xFFFFFFFF);
  return FluxColors.primaryAction;
}

class _PremiumLogoRing extends StatelessWidget {
  final Widget child;
  final Color accentColor;
  final double size;

  const _PremiumLogoRing({required this.child, required this.accentColor, this.size = 60});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withOpacity(0.6),
            accentColor.withOpacity(0.8),
          ],
        ),
        boxShadow: [
          BoxShadow(
            color: accentColor.withOpacity(0.35),
            blurRadius: 12,
            spreadRadius: 2,
            offset: const Offset(0, 4),
          ),
          BoxShadow(
            color: Colors.black.withOpacity(0.4),
            blurRadius: 6,
            spreadRadius: -2,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Container(
        padding: const EdgeInsets.all(2), // Inner border space
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          color: Color(0xFF10141D), // Dark background behind logo
        ),
        child: ClipOval(child: child),
      ),
    );
  }
}
