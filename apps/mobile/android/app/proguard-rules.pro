# ML Kit Image Labeling incluye `linkfirebase`, que referencia
# com.google.firebase.iid.FirebaseInstanceId (excluido en build.gradle.kts por
# duplicar clases de firebase-messaging). Solo se usa para modelos AutoML
# remotos, que la app no usa; R8 no debe fallar por esa referencia.
-dontwarn com.google.firebase.iid.**
