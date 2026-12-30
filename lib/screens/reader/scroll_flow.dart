/// Dikey kaydırmada bölümleri tek ve kesintisiz bir metin gibi akıtır.
///
/// epub.js bölümleri kaydırdıkça ekler ve boyları stil ile yazı tipi
/// yerleşince değişir. Kendi düzeltmesi tarayıcınınkiyle üst üste binip okuru
/// ileri fırlatır; sonraki bölümü de ancak kaydırma durunca yükler. Burada:
///
/// * ekranın üstünde kalan bölüm büyüyünce okunan satır yerinde tutulur,
/// * gidilen yer (CFI, bölüm başı) metin yerleşene kadar hedefte tutulur,
/// * komşu bölümler kaydırma sürerken, iki ekran önceden yüklenir,
/// * paragrafın yalnızca sonu görünüyorsa okunan yer paragrafın başı değil
///   son sözcüğü olarak bildirilir.
///
/// [cfi] okunan yerdir; akış kurulunca oraya gidilir. Kurulum bir kez yapılır:
/// kuran çağrı `true`, sonrakiler `false` döner.
const installScrollFlow = """
(async function(cfi) {
  var manager = rendition && rendition.manager;
  if (!manager || manager._flows) return false;
  manager._flows = true;
  if (manager.settings.axis !== 'vertical') return true;

  var box = manager.container, goal = null;
  box.style.overflowAnchor = 'none';
  Object.defineProperty(manager.settings, 'offset', {
    get: function() { return Math.max(500, 2 * window.innerHeight); }
  });
  manager.counter = function() {};

  // Görünen alanda başlayan sözcük yoksa epub.js paragrafın ilk sözcüğünü
  // verir; kaydedilen yer geri düşer. Eşleyici sayfa düzeni değiştikçe yeniden
  // kurulduğu için türü düzeltilir.
  var mapping = Object.getPrototypeOf(manager.mapping);
  if (!mapping._endsKept) {
    mapping._endsKept = true;
    var startOf = mapping.findTextStartRange;
    mapping.findTextStartRange = function(node, start, end) {
      var range = startOf.call(this, node, start, end);
      if (this.horizontal || range.getBoundingClientRect().top >= start)
        return range;
      var words = this.splitTextNodeIntoRanges(node);
      return words[words.length - 1];
    };
  }

  function scrollTo(top) {
    box.scrollTop = top;
    manager.scrollTop = box.scrollTop;
    if (goal) goal.at = box.scrollTop;
  }

  function place(view) {
    var top = view.element.offsetTop;
    if (goal.target) {
      try { top += view.locationOf(goal.target).top; } catch (e) { return; }
    }
    scrollTo(top);
  }

  function follow(view) {
    var reframe = view.reframe;
    view.reframe = function(width, height) {
      var from = box.scrollTop;
      var edge = box.getBoundingClientRect();
      var before = view.element.getBoundingClientRect();
      reframe.call(view, width, height);
      var grown = view.element.getBoundingClientRect().height - before.height;
      if (!grown) return;
      // Okur kaydırdıysa veya süre dolduysa hedef bırakılır.
      if (goal && (Date.now() > goal.until ||
          (goal.at !== undefined && Math.abs(from - goal.at) > 2))) goal = null;
      if (goal && view.section.index === goal.index) return place(view);
      var above = view !== manager.views.last() &&
        before.bottom <= edge.bottom && (before.height
          ? before.top < edge.top - 1 : before.top <= edge.top + 1);
      if (!above && !view._owed) return;
      // Bölüm önce kısalıp sonra uzayabilir; kaydırma sınırına takılan pay
      // sonraki değişikliğe eklenir.
      var wanted = from + grown + (view._owed || 0);
      scrollTo(wanted);
      var owed = wanted - box.scrollTop;
      view._owed = Math.abs(owed) < 2 ? 0 : owed;
    };
  }
  manager.views.all().forEach(follow);
  var createView = manager.createView;
  manager.createView = function() {
    var view = createView.apply(manager, arguments);
    follow(view);
    return view;
  };

  manager.moveTo = function() {
    var view = goal && manager.views.all().find(function(view) {
      return view.section.index === goal.index;
    });
    if (view) place(view);
  };
  var display = manager.display;
  manager.display = function(section, target) {
    // Boşaltılmış komşu bölümde yer bulunamaz; baştan yüklenir.
    var shown = manager.views.find(section);
    if (shown && !shown.displayed) manager.clear();
    var mine = goal = {
      index: section.index,
      target: typeof target === 'string' && target !== section.href
        ? target : null,
      until: Date.now() + 1500
    };
    return display.call(manager, section, target).then(function(result) {
      if (goal === mine) goal.at = box.scrollTop;
      return result;
    });
  };

  var checked = 0;
  box.addEventListener('scroll', function() {
    var now = Date.now();
    if (now - checked < 150) return;
    checked = now;
    manager.q.enqueue(function() { return manager.check(); });
  });

  // Web görünümü boyutunu geç alırsa epub.js bölümleri temizler ve bildirilmiş
  // bir yer yoksa boş kalır.
  rendition.on('resized', function() {
    if (!rendition.location) rendition.display(cfi || undefined);
  });

  function pause() {
    return new Promise(function(done) { setTimeout(done, 50); });
  }
  for (var i = 0; i < 60 && !box.clientHeight; i++) await pause();
  try { if (cfi) await rendition.display(cfi); } catch (e) {}
  // Yazı tipi yerleşene kadar bölümün boyu ve okunan yer oynar.
  var height = 0, still = 0;
  for (var j = 0; j < 40 && still < 2; j++) {
    await pause();
    still = manager.views.length() && box.scrollHeight === height ? still + 1 : 0;
    height = box.scrollHeight;
  }
  return true;
})""";
