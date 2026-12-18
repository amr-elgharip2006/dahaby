/// The app's language for code with no BuildContext, like the messages the
/// repositories return. The app keeps it in step with the chosen locale.
abstract final class AppLang {
  static bool isEnglish = false;

  static String t(String ar, String en) => isEnglish ? en : ar;
}
