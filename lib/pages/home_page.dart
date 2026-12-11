import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

class MyHomePage extends StatefulWidget {
  const MyHomePage({super.key});

  @override
  State<MyHomePage> createState() => _MyHomePageState();
}

class _MyHomePageState extends State<MyHomePage> {
  static const _fallbackLocation = {
    'name': 'Berlin',
    'country': 'Germany',
    'latitude': 52.52,
    'longitude': 13.405,
  };

  int _selectedIndex = 0;
  bool _isFahrenheit = false;
  bool _isLoading = true;
  String? _error;
  Map<String, dynamic> _location = _fallbackLocation;
  Map<String, dynamic>? _weather;

  @override
  void initState() {
    super.initState();
    _loadWeather(_fallbackLocation);
  }

  Future<void> _loadWeather(Map<String, dynamic> location) async {
    setState(() {
      _isLoading = true;
      _error = null;
      _location = location;
    });

    final latitude = location['latitude'];
    final longitude = location['longitude'];
    final uri = Uri.parse(
      'https://api.open-meteo.com/v1/forecast'
      '?latitude=$latitude&longitude=$longitude'
      '&current=temperature_2m,relative_humidity_2m,apparent_temperature,is_day,precipitation,weather_code,pressure_msl,wind_speed_10m'
      '&hourly=temperature_2m,weather_code,precipitation_probability,relative_humidity_2m'
      '&daily=weather_code,temperature_2m_max,temperature_2m_min,sunrise,sunset,precipitation_probability_max,uv_index_max'
      '&timezone=auto&forecast_days=7',
    );

    try {
      final response = await http.get(uri);
      if (response.statusCode != 200)
        throw Exception('Weather service unavailable');
      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      if (!mounted) return;
      setState(() {
        _weather = decoded;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _weather = null;
        _error = 'Could not refresh live weather.';
        _isLoading = false;
      });
    }
  }

  double _temperature(dynamic value) {
    final celsius = (value as num).toDouble();
    return _isFahrenheit ? celsius * 9 / 5 + 32 : celsius;
  }

  String _temp(dynamic value) => '${_temperature(value).round()}°';

  String _unitLabel() => _isFahrenheit ? '°F' : '°C';

  Future<void> _searchLocation() async {
    final controller = TextEditingController();
    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            List<Map<String, dynamic>> matches = [];
            bool searching = false;

            Future<void> search(String query) async {
              if (query.trim().length < 2) return;
              setSheetState(() => searching = true);
              try {
                final uri = Uri.parse(
                  'https://geocoding-api.open-meteo.com/v1/search?name=${Uri.encodeComponent(query)}&count=8&language=en&format=json',
                );
                final response = await http.get(uri);
                final data = jsonDecode(response.body) as Map<String, dynamic>;
                setSheetState(() {
                  matches = ((data['results'] as List<dynamic>?) ?? const [])
                      .map((item) => item as Map<String, dynamic>)
                      .toList();
                  searching = false;
                });
              } catch (_) {
                setSheetState(() => searching = false);
              }
            }

            return Container(
              height: MediaQuery.of(context).size.height * 0.72,
              decoration: const BoxDecoration(
                color: Color(0xFFF7F9FC),
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  children: [
                    const SizedBox(height: 10),
                    Container(
                      width: 42,
                      height: 5,
                      decoration: BoxDecoration(
                        color: const Color(0xFFD7DEEA),
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
                      child: TextField(
                        controller: controller,
                        autofocus: true,
                        onSubmitted: search,
                        onChanged: (value) {
                          if (value.length >= 2) search(value);
                        },
                        decoration: InputDecoration(
                          hintText: 'Search city',
                          prefixIcon: const Icon(Icons.search_rounded),
                          suffixIcon: IconButton(
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () => Navigator.pop(sheetContext),
                          ),
                          filled: true,
                          fillColor: Colors.white,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    if (searching) const LinearProgressIndicator(minHeight: 2),
                    Expanded(
                      child: ListView.separated(
                        padding: const EdgeInsets.fromLTRB(12, 6, 12, 20),
                        itemCount: matches.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, index) {
                          final match = matches[index];
                          final name = match['name'] as String;
                          final country = (match['country'] as String?) ?? '';
                          final admin = (match['admin1'] as String?) ?? '';
                          return ListTile(
                            leading: const CircleAvatar(
                              backgroundColor: Color(0xFFEAF1FF),
                              child: Icon(
                                Icons.location_on_outlined,
                                color: Color(0xFF4F79D1),
                              ),
                            ),
                            title: Text(
                              name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(
                              [
                                admin,
                                country,
                              ].where((part) => part.isNotEmpty).join(', '),
                            ),
                            onTap: () => Navigator.pop(sheetContext, match),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
    controller.dispose();
    if (result != null) await _loadWeather(result);
  }

  ({IconData icon, String label}) _condition(int code) {
    if (code == 0) return (icon: Icons.wb_sunny_rounded, label: 'Clear sky');
    if (code <= 3)
      return (icon: Icons.wb_cloudy_rounded, label: 'Partly cloudy');
    if (code <= 48) return (icon: Icons.cloud_rounded, label: 'Foggy');
    if (code <= 67) return (icon: Icons.grain_rounded, label: 'Rain');
    if (code <= 77) return (icon: Icons.ac_unit_rounded, label: 'Snow');
    if (code <= 82)
      return (icon: Icons.thunderstorm_rounded, label: 'Rain showers');
    return (icon: Icons.bolt_rounded, label: 'Thunderstorm');
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final background = isDark
        ? const Color(0xFF101827)
        : const Color(0xFFF4F7FB);

    return Scaffold(
      backgroundColor: background,
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => _loadWeather(_location),
          child: CustomScrollView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            slivers: [
              SliverToBoxAdapter(child: _buildHeader(context)),
              if (_error != null)
                SliverToBoxAdapter(
                  child: _messageCard(
                    Icons.cloud_off_rounded,
                    _error!,
                    'Using demo mode until the connection returns',
                  ),
                ),
              if (_weather == null)
                SliverToBoxAdapter(child: _buildFallbackCard(context))
              else ...[
                SliverToBoxAdapter(child: _buildCurrentCard(context)),
                SliverToBoxAdapter(child: _buildHourly(context)),
                SliverToBoxAdapter(child: _buildDetails(context)),
                if (_selectedIndex == 1)
                  SliverToBoxAdapter(child: _buildForecast(context)),
              ],
              const SliverToBoxAdapter(child: SizedBox(height: 100)),
            ],
          ),
        ),
      ),
      bottomNavigationBar: _buildNav(context, isDark),
    );
  }

  Widget _buildHeader(BuildContext context) {
    final name = _location['name'] as String;
    final country = (_location['country'] as String?) ?? '';
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
      child: Row(
        children: [
          Expanded(
            child: InkWell(
              onTap: _searchLocation,
              borderRadius: BorderRadius.circular(14),
              child: Row(
                children: [
                  const Icon(
                    Icons.location_on_rounded,
                    color: Color(0xFF5B8DEF),
                    size: 22,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (country.isNotEmpty)
                          Text(
                            country,
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade600,
                            ),
                          ),
                      ],
                    ),
                  ),
                  const Icon(Icons.keyboard_arrow_down_rounded),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          _iconButton(Icons.notifications_none_rounded, () {}),
          const SizedBox(width: 8),
          _iconButton(
            Icons.refresh_rounded,
            _isLoading ? null : () => _loadWeather(_location),
          ),
        ],
      ),
    );
  }

  Widget _iconButton(IconData icon, VoidCallback? onTap) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(color: Colors.black.withOpacity(.05), blurRadius: 12),
        ],
      ),
      child: IconButton(onPressed: onTap, icon: Icon(icon, size: 21)),
    );
  }

  Widget _buildFallbackCard(BuildContext context) {
    if (_isLoading)
      return const Padding(
        padding: EdgeInsets.only(top: 100),
        child: Center(child: CircularProgressIndicator()),
      );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 40, 20, 20),
      child: _messageCard(
        Icons.wifi_find_rounded,
        'Live weather unavailable',
        'Check your connection, then pull down to retry',
      ),
    );
  }

  Widget _messageCard(IconData icon, String title, String subtitle) {
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 10, 20, 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF4E6),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Icon(icon, color: const Color(0xFFD98835)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(
                  subtitle,
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade700),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCurrentCard(BuildContext context) {
    final current = _weather!['current'] as Map<String, dynamic>;
    final code = (current['weather_code'] as num).toInt();
    final condition = _condition(code);
    final temperature = _temperature(current['temperature_2m']);
    final apparent = _temperature(current['apparent_temperature']);
    final isDay = (current['is_day'] as num).toInt() == 1;

    return Container(
      margin: const EdgeInsets.fromLTRB(20, 8, 20, 12),
      height: 300,
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: isDay
              ? const [Color(0xFF77A8F8), Color(0xFF4D7FDD)]
              : const [Color(0xFF29375E), Color(0xFF171D34)],
        ),
        borderRadius: BorderRadius.circular(30),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF5579B8).withOpacity(.24),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(.16),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text(
                  'Now',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                _unitLabel(),
                style: const TextStyle(
                  color: Colors.white70,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const Spacer(),
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${temperature.round()}°',
                      style: const TextStyle(
                        fontSize: 76,
                        height: 1,
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -5,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      condition.label,
                      style: const TextStyle(
                        fontSize: 18,
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Feels like ${apparent.round()}°',
                      style: const TextStyle(
                        fontSize: 13,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(condition.icon, size: 105, color: Colors.white),
            ],
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(.12),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [
                _currentStat(
                  Icons.water_drop_outlined,
                  '${current['relative_humidity_2m']}%',
                  'Humidity',
                ),
                _currentStat(
                  Icons.air_rounded,
                  '${(current['wind_speed_10m'] as num).round()} km/h',
                  'Wind',
                ),
                _currentStat(
                  Icons.speed_rounded,
                  '${(current['pressure_msl'] as num).round()} hPa',
                  'Pressure',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _currentStat(IconData icon, String value, String label) {
    return Column(
      children: [
        Icon(icon, color: Colors.white, size: 19),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w800,
            fontSize: 12,
          ),
        ),
        Text(
          label,
          style: const TextStyle(color: Colors.white70, fontSize: 10),
        ),
      ],
    );
  }

  Widget _buildHourly(BuildContext context) {
    final hourly = _weather!['hourly'] as Map<String, dynamic>;
    final times = hourly['time'] as List<dynamic>;
    final temperatures = hourly['temperature_2m'] as List<dynamic>;
    final codes = hourly['weather_code'] as List<dynamic>;
    final rain = hourly['precipitation_probability'] as List<dynamic>;
    final nowTime = _weather!['current']['time'] as String;
    var start = times.indexWhere(
      (time) => time.toString().compareTo(nowTime) >= 0,
    );
    if (start < 0) start = 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 14, 20, 10),
          child: Text(
            'Today',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
        ),
        SizedBox(
          height: 128,
          child: ListView.builder(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            itemCount: 12,
            itemBuilder: (_, index) {
              final dataIndex = start + index;
              if (dataIndex >= times.length) return const SizedBox();
              final hour = DateTime.parse(times[dataIndex].toString()).hour;
              final code = (codes[dataIndex] as num).toInt();
              final condition = _condition(code);
              final chance = (rain[dataIndex] as num?)?.round() ?? 0;
              return Container(
                width: 76,
                margin: const EdgeInsets.symmetric(horizontal: 6),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: index == 0 ? const Color(0xFF5B8DEF) : Colors.white,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    Text(
                      index == 0
                          ? 'Now'
                          : '${hour.toString().padLeft(2, '0')}:00',
                      style: TextStyle(
                        fontSize: 11,
                        color: index == 0 ? Colors.white : Colors.grey.shade600,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Icon(
                      condition.icon,
                      color: index == 0
                          ? Colors.white
                          : const Color(0xFF667085),
                      size: 28,
                    ),
                    Text(
                      _temp(temperatures[dataIndex]),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: index == 0
                            ? Colors.white
                            : const Color(0xFF1E293B),
                      ),
                    ),
                    if (chance > 0)
                      Text(
                        '$chance%',
                        style: TextStyle(
                          fontSize: 9,
                          color: index == 0
                              ? Colors.white70
                              : const Color(0xFF5B8DEF),
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildDetails(BuildContext context) {
    final current = _weather!['current'] as Map<String, dynamic>;
    final daily = _weather!['daily'] as Map<String, dynamic>;
    final uv = ((daily['uv_index_max'] as List<dynamic>).first as num).round();

    final items = [
      (
        Icons.air_rounded,
        'Wind',
        '${(current['wind_speed_10m'] as num).round()} km/h',
      ),
      (
        Icons.water_drop_outlined,
        'Humidity',
        '${current['relative_humidity_2m']}%',
      ),
      (Icons.wb_sunny_outlined, 'UV index', '$uv'),
      (Icons.visibility_outlined, 'Visibility', '10 km'),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 18, 20, 10),
          child: Text(
            'Weather details',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: 1.65,
            ),
            itemCount: items.length,
            itemBuilder: (_, index) {
              final item = items[index];
              return Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: const Color(0xFFEAF1FF),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        item.$1,
                        color: const Color(0xFF557FCB),
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            item.$2,
                            style: TextStyle(
                              fontSize: 11,
                              color: Colors.grey.shade600,
                            ),
                          ),
                          Text(
                            item.$3,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildForecast(BuildContext context) {
    final daily = _weather!['daily'] as Map<String, dynamic>;
    final dates = daily['time'] as List<dynamic>;
    final codes = daily['weather_code'] as List<dynamic>;
    final maxes = daily['temperature_2m_max'] as List<dynamic>;
    final mins = daily['temperature_2m_min'] as List<dynamic>;
    final rain = daily['precipitation_probability_max'] as List<dynamic>;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.fromLTRB(20, 18, 20, 10),
          child: Text(
            '7-day forecast',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
        ),
        Container(
          margin: const EdgeInsets.symmetric(horizontal: 20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            children: List.generate(dates.length, (index) {
              final date = DateTime.parse(dates[index].toString());
              final day = index == 0
                  ? 'Today'
                  : const [
                      'Mon',
                      'Tue',
                      'Wed',
                      'Thu',
                      'Fri',
                      'Sat',
                      'Sun',
                    ][date.weekday - 1];
              final condition = _condition((codes[index] as num).toInt());
              final chance = (rain[index] as num?)?.round() ?? 0;
              return Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    SizedBox(
                      width: 58,
                      child: Text(
                        day,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    Icon(
                      condition.icon,
                      size: 24,
                      color: const Color(0xFF6D86B6),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        condition.label,
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ),
                    if (chance > 0)
                      Text(
                        '$chance%',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFF5B8DEF),
                        ),
                      ),
                    const SizedBox(width: 12),
                    Text(
                      '${_temp(maxes[index])}  ',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    Text(
                      _temp(mins[index]),
                      style: TextStyle(color: Colors.grey.shade500),
                    ),
                  ],
                ),
              );
            }),
          ),
        ),
      ],
    );
  }

  Widget _buildNav(BuildContext context, bool isDark) {
    return Container(
      margin: const EdgeInsets.fromLTRB(18, 0, 18, 12),
      height: 68,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1C2638) : Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(.08),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          _navItem(0, Icons.home_rounded, 'Today'),
          _navItem(1, Icons.calendar_month_rounded, 'Forecast'),
          _navItem(2, Icons.settings_rounded, 'Settings'),
        ],
      ),
    );
  }

  Widget _navItem(int index, IconData icon, String label) {
    final selected = _selectedIndex == index;
    if (index == 2) {
      return Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: () => _openSettings(),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                color: selected ? const Color(0xFF5B8DEF) : Colors.grey,
              ),
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  color: selected ? const Color(0xFF5B8DEF) : Colors.grey,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      );
    }
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: () => setState(() => _selectedIndex = index),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: selected ? const Color(0xFF5B8DEF) : Colors.grey),
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                color: selected ? const Color(0xFF5B8DEF) : Colors.grey,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openSettings() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Center(
                child: SizedBox(width: 42, child: Divider(thickness: 5)),
              ),
              const SizedBox(height: 12),
              const Text(
                'Settings',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 18),
              const Text(
                'Temperature unit',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              SegmentedButton<bool>(
                segments: const [
                  ButtonSegment(value: false, label: Text('Celsius  °C')),
                  ButtonSegment(value: true, label: Text('Fahrenheit  °F')),
                ],
                selected: {_isFahrenheit},
                onSelectionChanged: (values) {
                  setState(() => _isFahrenheit = values.first);
                  Navigator.pop(context);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}
