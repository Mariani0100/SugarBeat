import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../providers/language_provider.dart';
import '../providers/user_provider.dart';
import '../services/education_service.dart';
import '../utils/ui_helpers.dart';
import 'notifications_screen.dart';

// --- BILINGUAL CONTENT HELPERS FOR CURATED GUIDES ---
String _getArticleTitle(ArticleModel art, bool isMalay) {
  if (!isMalay || art.isExternal) return art.title;
  switch (art.id) {
    case 'art_1':
      return 'Kawal Tekanan Darah Melalui Pemakanan';
    case 'art_2':
      return 'Memahami Glukosa Darah & Makanan Tempatan';
    case 'art_3':
      return 'Penjagaan Bersama: Hipertensi & Diabetes';
    case 'art_4':
      return 'Tanda Amaran & Bila Perlu Dapatkan Rawatan';
    case 'art_5':
      return 'Cara Mengambil Bacaan TD & Glukosa yang Tepat';
    default:
      return art.title;
  }
}

String _getArticleSubtitle(ArticleModel art, bool isMalay) {
  if (!isMalay || art.isExternal) return art.subtitle;
  switch (art.id) {
    case 'art_1':
      return 'Had garam, makanan kaya kalium, dan perancangan hidangan Malaysia.';
    case 'art_2':
      return 'Indeks glisemik, kawalan karbohidrat, dan snek sihat.';
    case 'art_3':
      return 'Bagaimana dua keadaan ini bergabung dan cara lindungi jantung anda.';
    case 'art_4':
      return 'Tanda kecemasan krisis hipertensi dan perubahan mendadak glukosa.';
    case 'art_5':
      return 'Teknik pemantauan di rumah langkah demi langkah untuk bacaan tepat.';
    default:
      return art.subtitle;
  }
}

String _getArticleContent(ArticleModel art, bool isMalay) {
  if (!isMalay || art.isExternal) return art.fullContent;
  switch (art.id) {
    case 'art_1':
      return """Tekanan darah tinggi (hipertensi) sering dipanggil 'pembunuh senyap' kerana ia biasanya tidak menunjukkan gejala ketara sehingga komplikasi serius berlaku.

1. Waspada Garam Tersembunyi (Natrium)
Dalam masakan Malaysia, natrium tinggi sering tersembunyi di dalam kuah, kicap, sambal, makanan terawet, dan kiub perasa.
• Sasaran: Hadkan pengambilan natrium harian di bawah 2,000 mg (kira-kira 1 sudu teh garam).
• Tip praktikal: Minta 'kurang masin' semasa makan di luar, dan elakkan menghirup kuah kari atau sup mi sehingga habis.

2. Lebihkan Makanan Kaya Kalium
Kalium membantu mengimbangi jumlah natrium dalam sel badan anda.
• Ambil sumber kalium tempatan seperti pisang, bayam, betik, dan air kelapa (tanpa gula).

3. Pemantauan Berkala
Periksa tekanan darah anda pada waktu yang sama setiap pagi dan petang. Sentiasa berehat tenang selama 5 minit sebelum mencatat bacaan.""";
    case 'art_2':
      return """Menguruskan Diabetes Tahap 2 adalah tentang mengekalkan paras gula darah yang stabil, mengelakkan lonjakan tinggi dan penurunan bahaya (hipoglisemia).

1. Porsi Karbohidrat & Konsep 'Suku-Suku Separuh'
Kementerian Kesihatan Malaysia menyarankan kaedah pinggan Suku-Suku Separuh:
• 1/4 Pinggan Karbohidrat: Nasi beras perang, roti bijirin penuh, atau oat.
• 1/4 Pinggan Protein: Ikan, ayam tanpa kulit, tauhu, atau telur.
• 1/2 Pinggan Sayur & Buah: Serat melambatkan pencernaan karbohidrat, mencegah kenaikan gula mendadak.

2. Kawal Minuman Manis
Minuman manis seperti Teh Tarik, Sirap, dan air berkarbonat meningkatkan paras gula dengan pantas. Tukar kepada air kosong, teh cina, atau pesan minuman 'kosong'.

3. Waktu Menguji Glukosa
• Sebelum makan (Before meal): Sebelum sarapan, makan tengah hari atau malam (Sasaran: 4.4 hingga 7.0 mmol/L).
• Selepas makan (Post-meal 2h): 2 jam selepas mula makan (Sasaran: 4.4 hingga 8.5 mmol/L).""";
    case 'art_3':
      return """Apabila tekanan darah tinggi dan diabetes berlaku serentak, ia meningkatkan risiko kardiovaskular secara berganda. Gula tinggi mengeraskan saluran darah, manakala tekanan tinggi membebankan dinding salur darah ke organ penting.

1. Kesan Berganda
Gabungan glukosa tidak terkawal dan tekanan darah tinggi meningkatkan risiko kerosakan buah pinggang dan serangan jantung. Inilah sebabnya aplikasi kami menandakan kenaikan serentak kedua-dua TD dan glukosa bersama-sama (Sederhana — kedua-duanya ditandakan, atau Tinggi — kedua-duanya ditandakan) supaya kedua-dua bacaan dapat ditangani dengan jelas.

2. Kepatuhan Ubat Sangat Penting
Mengambil ubat mengikut jadual mengelakkan lonjakan tekanan dan gula. Jangan sesekali melangkau ubat darah tinggi walaupun berasa sihat.

3. Senaman Aerobik Berkala
Sasarkan 30 minit aktiviti sederhana (seperti berjalan pantas) 5 hari seminggu. Senaman membantu menurunkan rintangan insulin dan melegakan saluran darah.""";
    case 'art_4':
      return """Dapatkan rawatan kecemasan segera atau hubungi 999 jika anda mengalami gejala akut berikut:

1. Tanda Bahaya Krisis Hipertensi (TD > 180/120 mmHg)
• Sakit kepala yang teruk dan tiba-tiba disertai penglihatan kabur atau kekeliruan.
• Sakit dada, rasa ketat, atau tekanan yang merebak ke rahang atau lengan kiri.
• Sesak nafas secara tiba-tiba semasa berehat.
• Kebas atau lemah pada sebelah bahagian badan.

2. Hiperglisemia Teruk (Glukosa > 15.0 mmol/L)
• Dahaga yang melampau disertai loya, muntah, atau kekeliruan.
• Nafas berbau buah atau pernafasan yang cepat dan dalam.

3. Hipoglisemia Teruk (Glukosa < 3.9 mmol/L)
• Berpeluh sejuk, menggigil, pening, pucat, dan rasa keliru.
• Tindakan segera: Ambil 15 gram gula pantas (cth: 3 biji gula-gula atau setengah cawan jus buah) dan uji semula paras gula dalam 15 minit.""";
    case 'art_5':
      return """Bacaan di rumah yang tepat membantu anda dan doktor membuat keputusan kesihatan yang lebih selamat.

1. Mengukur Tekanan Darah dengan Betul
• Berehat dengan tenang sekurang-kurangnya 5 minit sebelum menekan Mula.
• Elakkan kafein, merokok atau bersenam selama 30 minit sebelum pengukuran.
• Duduk tegak dengan belakang disokong, kaki rata di atas lantai (tidak bersilang), dan lengan diletakkan separas jantung.
• Pasang manset terus pada kulit lengan, bukan di atas baju tebal.

2. Mengukur Glukosa Darah dengan Betul
• Basuh dan keringkan tangan dengan sabun dan air suam (sisa makanan pada jari boleh menaikkan bacaan secara palsu).
• Cucuk bahagian tepi hujung jari untuk mengurangkan rasa sakit.
• Sentuhkan titisan darah dengan lembut pada jalur ujian tanpa memicit jari terlalu kuat.
• Labelkan bacaan anda dengan tepat sebagai Sebelum makan atau Selepas makan (2 jam).""";
    default:
      return art.fullContent;
  }
}

String _getCategoryLabel(String category, bool isMalay) {
  if (!isMalay) return category;
  switch (category) {
    case 'Hypertension':
      return 'Hipertensi';
    case 'Diabetes':
      return 'Diabetes';
    case 'Both':
      return 'Kedua-duanya';
    case 'Emergency':
      return 'Kecemasan';
    case 'Diet & Activity':
      return 'Diet & Aktiviti';
    case 'How to Measure':
      return 'Cara Mengukur';
    default:
      return category;
  }
}

String _formatReadTime(String readTime, bool isMalay) {
  if (!isMalay) return readTime;
  return readTime.replaceAll('min read', 'min bacaan');
}

// --- ARTICLE DETAIL SCREEN ---
class ArticleDetailScreen extends StatefulWidget {
  final ArticleModel article;
  const ArticleDetailScreen({super.key, required this.article});

  @override
  State<ArticleDetailScreen> createState() => _ArticleDetailScreenState();
}

class _ArticleDetailScreenState extends State<ArticleDetailScreen> {
  final EducationService _eduService = EducationService();

  @override
  void initState() {
    super.initState();
    _eduService.markArticleOpenedAndCache(widget.article);
  }

  Future<void> _openSourceUrl(String url, bool isMalay) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (e) {
      if (mounted) {
        UIHelpers.showError(
          context,
          isMalay
              ? 'Tidak dapat membuka pautan sumber.'
              : 'Could not open source link.',
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final isMalay = lang.isMalay;
    final article = widget.article;
    final isEmergency = article.category == 'Emergency';

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: UIHelpers.statusBarStyle(context),
      child: Scaffold(
        backgroundColor: UIHelpers.bg(context),
        body: Column(
          children: [
            Container(
              decoration: BoxDecoration(
                color: UIHelpers.headerBg(context),
                border: Border(
                  bottom: BorderSide(
                    color: UIHelpers.headerBorderColor(context),
                    width: 1.0,
                  ),
                ),
              ),
              padding: EdgeInsets.only(
                top: MediaQuery.of(context).padding.top + 6,
                left: 8.0,
                right: 14.0,
                bottom: 12.0,
              ),
              child: Row(
                children: [
                  IconButton(
                    icon: Icon(Icons.arrow_back_rounded,
                        color: UIHelpers.headerFg(context), size: 22),
                    onPressed: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          _getCategoryLabel(article.category, isMalay)
                              .toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w900,
                            color: isEmergency
                                ? UIHelpers.dangerRed
                                : UIHelpers.headerFg(context),
                            letterSpacing: 0.4,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _formatReadTime(article.readTime, isMalay),
                          style: TextStyle(
                            fontSize: 10.5,
                            color: UIHelpers.headerSubFg(context),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  UIHelpers.buildClinicalBadge(
                    text: lang.tr('offline_cached'),
                    color: UIHelpers.successGreen,
                    fontSize: 8.5,
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(14.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: UIHelpers.clinicalCardDecoration(context,
                          borderRadius: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _getArticleTitle(article, isMalay),
                            style: TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w900,
                              color: UIHelpers.textMain(context),
                              height: 1.25,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            _getArticleSubtitle(article, isMalay),
                            style: TextStyle(
                              fontSize: 12.5,
                              color: UIHelpers.textMuted(context),
                              height: 1.4,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            child: Divider(
                              height: 1,
                              color: UIHelpers.inputBorderColor(context),
                            ),
                          ),
                          Text(
                            _getArticleContent(article, isMalay),
                            style: TextStyle(
                              fontSize: 13.5,
                              height: 1.65,
                              color: UIHelpers.textMain(context),
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: UIHelpers.clinicalCardDecoration(context,
                          borderRadius: 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            isMalay
                                ? 'RUJUKAN SUMBER RASMI'
                                : 'AUTHORITATIVE SOURCE REFERENCE',
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                              color: UIHelpers.textMuted(context),
                              letterSpacing: 0.4,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            article.sourceName,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: UIHelpers.textMain(context),
                            ),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: () =>
                                _openSourceUrl(article.sourceUrl, isMalay),
                            icon: Icon(Icons.open_in_new_rounded,
                                size: 15,
                                color: UIHelpers.primaryAdaptive(context)),
                            label: Text(
                              lang.tr('open_original_source').toUpperCase(),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: UIHelpers.primaryAdaptive(context),
                                letterSpacing: 0.3,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              side: BorderSide(
                                  color: UIHelpers.primaryAdaptive(context)),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// --- EDUCATIONAL HUB MAIN SCREEN ---
class EducationalHubScreen extends StatefulWidget {
  const EducationalHubScreen({super.key});

  @override
  State<EducationalHubScreen> createState() => _EducationalHubScreenState();
}

class _EducationalHubScreenState extends State<EducationalHubScreen> {
  final EducationService _eduService = EducationService();
  final TextEditingController _searchController = TextEditingController();

  String _selectedFilter = 'All';
  String _searchQuery = '';
  List<ArticleModel> _articles = [];
  Set<String> _openedIds = {};
  bool _isLoading = true;
  String _loadedConditionsKey = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final userProv = context.watch<UserProvider>();
    final conditions = userProv.activeConditions.isNotEmpty
        ? userProv.activeConditions
        : ['Hypertension', 'Diabetes'];
    final key = conditions.join(',');
    if (key != _loadedConditionsKey) {
      _loadedConditionsKey = key;
      _loadArticles(conditions);
    }
  }

  Future<void> _loadArticles(List<String> conditions,
      {bool forceRefresh = false}) async {
    if (mounted) setState(() => _isLoading = true);

    final openedIds = await _eduService.getOpenedCachedIds();
    final loaded = await _eduService.loadArticles(
      conditions: conditions,
      forceRefresh: forceRefresh,
    );

    if (mounted) {
      setState(() {
        _openedIds = openedIds;
        _articles = loaded;
        _isLoading = false;
      });
    }
  }

  Future<void> _openArticle(ArticleModel article) async {
    await _eduService.markArticleOpenedAndCache(article);
    if (!mounted) return;
    setState(() => _openedIds.add(article.id));

    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => ArticleDetailScreen(article: article),
      ),
    );

    final refreshedIds = await _eduService.getOpenedCachedIds();
    if (mounted) {
      setState(() => _openedIds = refreshedIds);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final userProv = context.watch<UserProvider>();
    final dark = UIHelpers.isDark(context);
    final isMalay = lang.isMalay;

    final conditions = userProv.activeConditions.isNotEmpty
        ? userProv.activeConditions
        : ['Hypertension', 'Diabetes'];
    final showBp = conditions.contains('Hypertension');
    final showGlucose = conditions.contains('Diabetes');
    final showBoth = showBp && showGlucose;

    if ((_selectedFilter == 'Hypertension' && !showBp) ||
        (_selectedFilter == 'Diabetes' && !showGlucose) ||
        (_selectedFilter == 'Both' && !showBoth)) {
      _selectedFilter = 'All';
    }

    final filteredArticles = _articles.where((art) {
      if (_selectedFilter != 'All' && art.category != _selectedFilter) {
        return false;
      }
      if (_searchQuery.trim().isNotEmpty) {
        final q = _searchQuery.trim().toLowerCase();
        final title = _getArticleTitle(art, isMalay).toLowerCase();
        final sub = _getArticleSubtitle(art, isMalay).toLowerCase();
        final body = _getArticleContent(art, isMalay).toLowerCase();
        final cat = _getCategoryLabel(art.category, isMalay).toLowerCase();
        if (!title.contains(q) &&
            !sub.contains(q) &&
            !body.contains(q) &&
            !cat.contains(q)) {
          return false;
        }
      }
      return true;
    }).toList();

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: UIHelpers.statusBarStyle(context),
      child: Scaffold(
        backgroundColor: UIHelpers.bg(context),
        body: Column(
          children: [
            // =================================================================
            // 1. HEADER
            // =================================================================
            Container(
              decoration: BoxDecoration(
                color: UIHelpers.headerBg(context),
                border: Border(
                  bottom: BorderSide(
                    color: UIHelpers.headerBorderColor(context),
                    width: 1.0,
                  ),
                ),
              ),
              padding: EdgeInsets.only(
                top: MediaQuery.of(context).padding.top + 6,
                left: 8.0,
                right: 8.0,
                bottom: 12.0,
              ),
              child: Row(
                children: [
                  IconButton(
                    icon: Icon(Icons.arrow_back_rounded,
                        color: UIHelpers.headerFg(context), size: 22),
                    onPressed: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          lang.tr('education_hub').toUpperCase(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w900,
                            color: UIHelpers.headerFg(context),
                            letterSpacing: 0.4,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          lang.tr('edu_sub'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            color: UIHelpers.headerSubFg(context),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.refresh_rounded,
                        color: UIHelpers.headerFg(context), size: 20),
                    tooltip: isMalay ? 'Muat semula' : 'Refresh feed',
                    onPressed: () =>
                        _loadArticles(conditions, forceRefresh: true),
                  ),
                  IconButton(
                    icon: Icon(Icons.notifications_none_rounded,
                        color: UIHelpers.headerFg(context), size: 21),
                    tooltip: lang.tr('notifications'),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const NotificationsScreen(),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // =================================================================
            // 2. SEARCH & PILL CATEGORY FILTER BAR
            // =================================================================
            Container(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              decoration: BoxDecoration(
                color: UIHelpers.cardBg(context),
                border: Border(
                  bottom:
                  BorderSide(color: UIHelpers.inputBorderColor(context)),
                ),
              ),
              child: Column(
                children: [
                  TextField(
                    controller: _searchController,
                    onChanged: (val) => setState(() => _searchQuery = val),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: UIHelpers.textMain(context),
                    ),
                    decoration: InputDecoration(
                      hintText: lang.tr('search_articles'),
                      hintStyle: TextStyle(
                        fontSize: 12.5,
                        color: UIHelpers.textMuted(context),
                      ),
                      prefixIcon: Icon(Icons.search_rounded,
                          size: 18, color: UIHelpers.textMuted(context)),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                        icon: const Icon(Icons.clear_rounded, size: 16),
                        onPressed: () {
                          _searchController.clear();
                          setState(() => _searchQuery = '');
                        },
                      )
                          : null,
                      filled: true,
                      fillColor: dark
                          ? const Color(0xFF1B164A)
                          : UIHelpers.lightBlueCanvas,
                      isDense: true,
                      contentPadding:
                      const EdgeInsets.symmetric(vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide(
                            color: UIHelpers.inputBorderColor(context)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(8),
                        borderSide: BorderSide(
                            color: UIHelpers.inputBorderColor(context)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _buildFilterTab(
                          'All',
                          lang.tr('all'),
                          dark ? UIHelpers.rosePink : UIHelpers.deepNavy,
                          dark,
                        ),
                        if (showBp) ...[
                          const SizedBox(width: 6),
                          _buildFilterTab(
                            'Hypertension',
                            lang.tr('hypertension'),
                            UIHelpers.vitalBpRose,
                            dark,
                          ),
                        ],
                        if (showGlucose) ...[
                          const SizedBox(width: 6),
                          _buildFilterTab(
                            'Diabetes',
                            lang.tr('diabetes'),
                            UIHelpers.primaryAdaptive(context),
                            dark,
                          ),
                        ],
                        if (showBoth) ...[
                          const SizedBox(width: 6),
                          _buildFilterTab(
                            'Both',
                            lang.tr('both'),
                            UIHelpers.accentPurpleAdaptive(context),
                            dark,
                          ),
                        ],
                        const SizedBox(width: 6),
                        _buildFilterTab(
                          'Diet & Activity',
                          _getCategoryLabel('Diet & Activity', isMalay),
                          UIHelpers.clinicalTeal,
                          dark,
                        ),
                        const SizedBox(width: 6),
                        _buildFilterTab(
                          'How to Measure',
                          _getCategoryLabel('How to Measure', isMalay),
                          UIHelpers.warningOrange,
                          dark,
                        ),
                        const SizedBox(width: 6),
                        _buildFilterTab(
                          'Emergency',
                          _getCategoryLabel('Emergency', isMalay),
                          UIHelpers.dangerRed,
                          dark,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // =================================================================
            // 3. CLEAN ICON-BASED ARTICLES LIST
            // =================================================================
            Expanded(
              child: _isLoading
                  ? Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  children: List.generate(
                    3,
                        (_) => Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: UIHelpers.buildSkeleton(
                          width: double.infinity, height: 86),
                    ),
                  ),
                ),
              )
                  : RefreshIndicator(
                onRefresh: () =>
                    _loadArticles(conditions, forceRefresh: true),
                color: UIHelpers.primaryAdaptive(context),
                child: filteredArticles.isEmpty
                    ? ListView(
                  children: [
                    const SizedBox(height: 80),
                    Icon(Icons.menu_book_outlined,
                        size: 42,
                        color: UIHelpers.textMuted(context)),
                    const SizedBox(height: 10),
                    Text(
                      isMalay
                          ? 'Tiada artikel sepadan ditemui.'
                          : 'No matching articles found.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: UIHelpers.textMuted(context),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                )
                    : ListView.builder(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 12),
                  itemCount: filteredArticles.length,
                  itemBuilder: (context, index) {
                    final art = filteredArticles[index];
                    final isEmergency =
                        art.category == 'Emergency';
                    final isCached = _openedIds.contains(art.id);

                    final Color catColor = isEmergency
                        ? UIHelpers.dangerRed
                        : (art.category == 'Hypertension'
                        ? UIHelpers.vitalBpRose
                        : art.category == 'Diet & Activity'
                        ? UIHelpers.clinicalTeal
                        : art.category == 'How to Measure'
                        ? UIHelpers.warningOrange
                        : UIHelpers.accentPurpleAdaptive(context));

                    return InkWell(
                      onTap: () => _openArticle(art),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(13),
                        decoration:
                        UIHelpers.clinicalCardDecoration(
                          context,
                          borderRadius: 10,
                          borderColor: isEmergency
                              ? UIHelpers.dangerRed
                              .withValues(alpha: 0.45)
                              : null,
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: catColor.withValues(alpha: 0.12),
                                borderRadius:
                                BorderRadius.circular(10),
                              ),
                              child: Icon(art.icon,
                                  color: catColor, size: 21),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment:
                                CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _getArticleTitle(art, isMalay),
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13.5,
                                      color: isEmergency
                                          ? UIHelpers.dangerRed
                                          : UIHelpers.textMain(
                                          context),
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '${_getArticleSubtitle(art, isMalay)} · ${_formatReadTime(art.readTime, isMalay)}',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: UIHelpers.textMuted(
                                          context),
                                      height: 1.35,
                                    ),
                                  ),
                                  if (art.isExternal ||
                                      isCached) ...[
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      children: [
                                        if (art.isExternal)
                                          UIHelpers
                                              .buildClinicalBadge(
                                            text: 'NIH MedlinePlus',
                                            color: UIHelpers
                                                .clinicalNavy,
                                            fontSize: 8.5,
                                          ),
                                        if (isCached)
                                          UIHelpers
                                              .buildClinicalBadge(
                                            text: lang.tr(
                                                'offline_cached'),
                                            color: UIHelpers
                                                .successGreen,
                                            fontSize: 8.5,
                                          ),
                                      ],
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(width: 6),
                            Icon(
                              Icons.arrow_forward_ios_rounded,
                              size: 13,
                              color: UIHelpers.textMuted(context),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFilterTab(
      String filterKey, String displayLabel, Color activeColor, bool dark) {
    final isSelected = _selectedFilter == filterKey;
    return InkWell(
      onTap: () => setState(() => _selectedFilter = filterKey),
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected
              ? activeColor
              : (dark ? const Color(0xFF1B164A) : UIHelpers.lightBlueCanvas),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color:
            isSelected ? activeColor : UIHelpers.inputBorderColor(context),
          ),
        ),
        child: Text(
          displayLabel,
          style: TextStyle(
            color: isSelected ? Colors.white : UIHelpers.textMuted(context),
            fontWeight: FontWeight.w800,
            fontSize: 10.5,
          ),
        ),
      ),
    );
  }
}