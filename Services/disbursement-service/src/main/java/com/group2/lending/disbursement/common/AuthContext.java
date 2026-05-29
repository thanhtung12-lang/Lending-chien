package com.group2.lending.disbursement.common;

import java.util.Map;

public final class AuthContext {
    private static final ThreadLocal<Map<String,Object>> CURRENT = new ThreadLocal<>();
    private AuthContext() {}
    public static void set(Map<String,Object> claims) { CURRENT.set(claims); }
    public static void clear() { CURRENT.remove(); }
    public static Map<String,Object> claims() { return CURRENT.get(); }
    public static String userId() { Map<String,Object> c = claims(); return c == null ? null : String.valueOf(c.get("sub")); }
    public static String username() { Map<String,Object> c = claims(); return c == null ? null : String.valueOf(c.get("username")); }
    public static String role() { Map<String,Object> c = claims(); return c == null ? null : String.valueOf(c.get("role")); }
    public static boolean hasRole(String... roles) {
        String current = role();
        if (current == null) return false;
        for (String role : roles) if (current.equals(role) || current.equals("ADMIN")) return true;
        return false;
    }
}
