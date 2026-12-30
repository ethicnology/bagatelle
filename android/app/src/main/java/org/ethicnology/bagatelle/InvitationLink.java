package org.ethicnology.bagatelle;

/** Policy for the native invitation inbox; URI parsing remains with Android. */
final class InvitationLink {
    private InvitationLink() {}

    static String acceptedLink(boolean view, String scheme, String host, String fragment) {
        if (!view || !("https".equals(scheme)
                || ("bagatelle".equals(scheme) && "invite".equals(host)))) {
            return null;
        }
        return fragment != null && fragment.startsWith("bagatelle=") ? "#" + fragment : null;
    }

    /** One pending link: a late reply must never clear a newer delivery. */
    static final class Inbox {
        private String pending;
        private int revision;

        int retainNewest(String link) {
            pending = link;
            return ++revision;
        }

        String take() {
            String link = pending;
            pending = null;
            return link;
        }

        boolean isCurrent(int candidate) {
            return candidate == revision;
        }
    }
}
