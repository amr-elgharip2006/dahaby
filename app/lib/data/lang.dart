abstract final class AppLang {
  static bool isEnglish = false;

  static String t(String ar, String en) => isEnglish ? en : ar;
}
