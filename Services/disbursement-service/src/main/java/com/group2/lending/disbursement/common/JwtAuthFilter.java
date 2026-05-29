package com.group2.lending.disbursement.common;

import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.http.HttpStatus;
import org.springframework.stereotype.Component;
import org.springframework.web.filter.OncePerRequestFilter;

import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.util.Base64;
import java.util.LinkedHashMap;
import java.util.Map;

@Component
public class JwtAuthFilter extends OncePerRequestFilter {
    @Value("${JWT_SECRET:demo-secret-change-me}")
    private String secret;

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain filterChain) throws ServletException, IOException {
        String path = request.getRequestURI();
        if (path.startsWith("/actuator/")) { filterChain.doFilter(request, response); return; }
        try {
            AuthContext.set(verify(request.getHeader("Authorization")));
            filterChain.doFilter(request, response);
        } catch (Exception ex) {
            response.setStatus(HttpStatus.UNAUTHORIZED.value());
            response.setContentType("application/json");
            String msg = ex.getMessage() == null ? "Unauthorized" : ex.getMessage().replace("\"", "\'");
            response.getWriter().write("{\"status\":401,\"error\":\"Unauthorized\",\"message\":\"" + msg + "\"}");
        } finally { AuthContext.clear(); }
    }

    private Map<String,Object> verify(String authorization) {
        if (authorization == null || !authorization.startsWith("Bearer ")) throw new IllegalArgumentException("Missing bearer token");
        String token = authorization.substring(7);
        String[] parts = token.split("\\.");
        if (parts.length != 3 || !sign(parts[0] + "." + parts[1]).equals(parts[2])) throw new IllegalArgumentException("Invalid token");
        String json = new String(Base64.getUrlDecoder().decode(parts[1]), StandardCharsets.UTF_8);
        Map<String,Object> out = new LinkedHashMap<>();
        for (String pair : json.replace("{", "").replace("}", "").replace("\"", "").split(",")) {
            String[] kv = pair.split(":", 2);
            if (kv.length == 2) out.put(kv[0], kv[1]);
        }
        if (Long.parseLong(String.valueOf(out.get("exp"))) < Instant.now().getEpochSecond()) throw new IllegalArgumentException("Token expired");
        return out;
    }
    private String sign(String value) {
        try {
            Mac mac = Mac.getInstance("HmacSHA256");
            mac.init(new SecretKeySpec(secret.getBytes(StandardCharsets.UTF_8), "HmacSHA256"));
            return Base64.getUrlEncoder().withoutPadding().encodeToString(mac.doFinal(value.getBytes(StandardCharsets.UTF_8)));
        } catch (Exception ex) { throw new IllegalStateException(ex); }
    }
}
