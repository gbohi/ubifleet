"""UbiFleet — URLs de l'application mobile (/api/v1/mobile/)"""

from django.urls import path
from . import views

LISTE = {'get': 'list', 'post': 'create'}
DETAIL = {'get': 'retrieve'}


def saisies(prefixe, vue):
    return [
        path(f'{prefixe}/', vue.as_view(LISTE, saisie=prefixe)),
        path(f'{prefixe}/<uuid:pk>/', vue.as_view(DETAIL, saisie=prefixe)),
    ]


urlpatterns = [
    path('accueil/', views.accueil),
    path('historique/', views.historique),
    path('referentiels/', views.referentiels),
    path('vehicules/', views.vehicules),
    path('vehicules/<uuid:pk>/contexte/', views.contexte_vehicule),
    *saisies('releves-km', views.MesRelevesViewSet),
    *saisies('prises', views.MesPrisesViewSet),
    *saisies('sinistres', views.MesSinistresViewSet),
    *saisies('signalements', views.MesSignalementsViewSet),
    *saisies('controles', views.MesControlesViewSet),
]
