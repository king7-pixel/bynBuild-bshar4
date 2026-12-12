import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

const Color forest = Color(0xFF123D32);
const Color darkForest = Color(0xFF092A23);
const Color gold = Color(0xFFC9A45C);
const Color pageColor = Color(0xFFFFF9EA);

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const BsharQuranApp());
}

class BsharQuranApp extends StatelessWidget {
  const BsharQuranApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'القرآن الكريم',
        debugShowCheckedModeBanner: false,
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(seedColor: forest),
          scaffoldBackgroundColor: const Color(0xFFF1EBDD),
        ),
        home: const QuranReader(),
      );
}

class QuranReader extends StatefulWidget {
  const QuranReader({super.key});

  @override
  State<QuranReader> createState() => _QuranReaderState();
}

class _QuranReaderState extends State<QuranReader> {
  final PageController _pageController = PageController();
  int _pageNumber = 1;
  int _bookmarkPage = 0;
  List<dynamic> _surahs = [];

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _initialize() async {
    final prefs = await SharedPreferences.getInstance();
    final lastPage = (prefs.getInt('lastPage') ?? 1).clamp(1, 604);
    final bookmark = (prefs.getInt('bookmarkPage') ?? 0).clamp(0, 604);
    if (!mounted) return;
    setState(() {
      _pageNumber = lastPage;
      _bookmarkPage = bookmark;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _pageController.hasClients) {
        _pageController.jumpToPage(lastPage - 1);
      }
    });
    _loadSurahs();
  }

  Future<void> _loadSurahs() async {
    try {
      final response = await http
          .get(Uri.parse('https://api.alquran.cloud/v1/surah'))
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) return;
      final decoded = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      if (mounted) setState(() => _surahs = decoded['data'] as List<dynamic>);
    } catch (_) {}
  }

  Future<void> _savePage(int page) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('lastPage', page);
  }

  Future<void> _onPageChanged(int index) async {
    final page = index + 1;
    if (mounted) setState(() => _pageNumber = page);
    await _savePage(page);
  }

  Future<void> _goToPage(int value) async {
    final target = value.clamp(1, 604);
    if (_pageController.hasClients) {
      await _pageController.animateToPage(
        target - 1,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeInOut,
      );
    }
  }

  Future<void> _openSurah(Map<String, dynamic> surah) async {
    try {
      final number = surah['number'] as int;
      final response = await http
          .get(Uri.parse('https://api.alquran.cloud/v1/surah/$number'))
          .timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) throw Exception();
      final decoded = jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
      final ayahs = (decoded['data'] as Map<String, dynamic>)['ayahs'] as List<dynamic>;
      await _goToPage((ayahs.first as Map<String, dynamic>)['page'] as int);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر فتح فهرس السورة. تحقق من الإنترنت.')),
      );
    }
  }

  void _showSurahList() {
    if (_surahs.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('قائمة السور تحتاج إلى اتصال بالإنترنت.')),
      );
      _loadSurahs();
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: pageColor,
      builder: (sheetContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: SizedBox(
            height: MediaQuery.of(sheetContext).size.height * 0.8,
            child: Column(children: [
              const Padding(
                padding: EdgeInsets.all(18),
                child: Text('فهرس السور', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
              ),
              Expanded(
                child: ListView.separated(
                  itemCount: _surahs.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final surah = _surahs[index] as Map<String, dynamic>;
                    return ListTile(
                      leading: CircleAvatar(backgroundColor: forest, foregroundColor: Colors.white, child: Text('${surah['number']}')),
                      title: Text(surah['name'] as String, style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text('${surah['englishName']} • ${surah['numberOfAyahs']} آية'),
                      onTap: () {
                        Navigator.pop(sheetContext);
                        _openSurah(surah);
                      },
                    );
                  },
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  void _showPageDialog() {
    final controller = TextEditingController(text: '$_pageNumber');
    showDialog<void>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('الانتقال إلى صفحة'),
          content: TextField(
            controller: controller,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(hintText: 'أدخل رقم الصفحة من 1 إلى 604', border: OutlineInputBorder()),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('إلغاء')),
            FilledButton(
              onPressed: () {
                final value = int.tryParse(controller.text);
                Navigator.pop(dialogContext);
                if (value != null && value >= 1 && value <= 604) {
                  _goToPage(value);
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('رقم الصفحة يجب أن يكون بين 1 و604')));
                }
              },
              child: const Text('انتقال'),
            ),
          ],
        ),
      ),
    ).then((_) => controller.dispose());
  }

  Future<void> _toggleBookmark() async {
    final next = _bookmarkPage == _pageNumber ? 0 : _pageNumber;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('bookmarkPage', next);
    if (!mounted) return;
    setState(() => _bookmarkPage = next);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(next == 0 ? 'تم حذف العلامة المرجعية' : 'تم حفظ موضع القراءة')),
    );
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(
            backgroundColor: darkForest,
            foregroundColor: Colors.white,
            centerTitle: true,
            title: const Column(children: [
              Text('القرآن الكريم', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 19)),
              Text('تطوير وبرمجة BSHAR', style: TextStyle(color: gold, fontSize: 11)),
            ]),
            actions: [IconButton(tooltip: 'فهرس السور', onPressed: _showSurahList, icon: const Icon(Icons.menu_book_rounded))],
          ),
          body: Column(children: [
            Container(
              color: forest,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(children: [
                const Icon(Icons.auto_stories, color: gold, size: 20),
                const SizedBox(width: 9),
                const Expanded(child: Text('مصحف المدينة المنورة • صور الصفحات الأصلية', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600))),
                Text('$_pageNumber / 604', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              ]),
            ),
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                itemCount: 604,
                onPageChanged: _onPageChanged,
                itemBuilder: (context, index) {
                  final page = index + 1;
                  return Container(
                    margin: const EdgeInsets.fromLTRB(10, 10, 10, 8),
                    padding: const EdgeInsets.all(5),
                    decoration: BoxDecoration(
                      color: pageColor,
                      border: Border.all(color: gold, width: 1.2),
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: const [BoxShadow(color: Color(0x18000000), blurRadius: 8, offset: Offset(0, 2))],
                    ),
                    child: Image.asset(
                      'assets/mushaf/$page.png',
                      fit: BoxFit.contain,
                      filterQuality: FilterQuality.high,
                      errorBuilder: (_, __, ___) => const Center(
                        child: Text('تعذر عرض صورة الصفحة. أعد بناء التطبيق من GitHub Actions.', textAlign: TextAlign.center),
                      ),
                    ),
                  );
                },
              ),
            ),
            Container(
              padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
              decoration: const BoxDecoration(color: Colors.white, boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 8)]),
              child: SafeArea(
                top: false,
                child: Row(children: [
                  IconButton(tooltip: 'الصفحة السابقة', onPressed: _pageNumber > 1 ? () => _goToPage(_pageNumber - 1) : null, icon: const Icon(Icons.chevron_right)),
                  Expanded(child: Slider(value: _pageNumber.toDouble(), min: 1, max: 604, divisions: 603, activeColor: forest, onChanged: (v) => _goToPage(v.round()))),
                  IconButton(tooltip: 'الصفحة التالية', onPressed: _pageNumber < 604 ? () => _goToPage(_pageNumber + 1) : null, icon: const Icon(Icons.chevron_left)),
                  IconButton(tooltip: 'حفظ موضع القراءة', onPressed: _toggleBookmark, icon: Icon(_bookmarkPage == _pageNumber ? Icons.bookmark : Icons.bookmark_border, color: _bookmarkPage == _pageNumber ? gold : forest)),
                  IconButton(tooltip: 'رقم الصفحة', onPressed: _showPageDialog, icon: const Icon(Icons.find_in_page, color: forest)),
                ]),
              ),
            ),
          ]),
        ),
      );
}
