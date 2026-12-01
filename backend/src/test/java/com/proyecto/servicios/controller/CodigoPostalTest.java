package com.proyecto.servicios.controller;

import com.proyecto.servicios.client.PostaliClient;
import com.proyecto.servicios.client.PostaliClient.Asentamiento;
import com.proyecto.servicios.client.PostaliClient.Respuesta;
import com.proyecto.servicios.config.LoginRateLimitProperties;
import com.proyecto.servicios.service.Impl.CatalogoServiceImpl;
import com.proyecto.servicios.service.Impl.LoginAttemptLimiter;
import feign.FeignException;
import org.junit.jupiter.api.Test;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.setup.MockMvcBuilders;

import javax.sql.DataSource;
import java.util.List;

import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

class CodigoPostalTest {
    private final PostaliClient postali = mock(PostaliClient.class);
    private final MockMvc mvc = MockMvcBuilders.standaloneSetup(new CatalogoController(
                    new CatalogoServiceImpl(mock(DataSource.class), postali),
                    new LoginAttemptLimiter(new LoginRateLimitProperties())))
            .setControllerAdvice(new GlobalApiExceptionHandler()).build();

    private org.springframework.test.web.servlet.ResultActions consultar(String cp) throws Exception {
        return mvc.perform(get("/api/catalogos/codigo-postal/" + cp).accept("application/json"));
    }

    @Test
    void devuelveColoniasSinRepetirYEnOrdenEnEspanol() throws Exception {
        when(postali.consultar("06000")).thenReturn(new Respuesta("Ciudad de México", "Cuauhtémoc", List.of(
                new Asentamiento("Guerrero"), new Asentamiento("Álamos"), new Asentamiento(" Guerrero "), new Asentamiento("Centro"))));
        consultar("06000").andExpect(status().isOk()).andExpect(jsonPath("codigo").value(1))
                .andExpect(jsonPath("datos.estado").value("Ciudad de México"))
                .andExpect(jsonPath("datos.municipio").value("Cuauhtémoc"))
                .andExpect(jsonPath("datos.colonias[0]").value("Álamos"))
                .andExpect(jsonPath("datos.colonias[1]").value("Centro"))
                .andExpect(jsonPath("datos.colonias.length()").value(3));
    }

    @Test
    void inexistenteEsCodigoCeroYSinServicioEs503() throws Exception {
        when(postali.consultar("00001")).thenThrow(mock(FeignException.NotFound.class));
        consultar("00001").andExpect(status().isOk()).andExpect(jsonPath("codigo").value(0));
        when(postali.consultar("00002")).thenThrow(mock(feign.RetryableException.class));
        consultar("00002").andExpect(status().isServiceUnavailable()).andExpect(jsonPath("codigo").value(2));
    }

    @Test
    void soloAceptaCincoDigitosYLimitaPorIp() throws Exception {
        for (String cp : List.of("123", "123456", "12a45")) consultar(cp).andExpect(status().isNotFound());
        when(postali.consultar("06000")).thenReturn(new Respuesta("E", "M", List.of()));
        for (int i = 0; i < 30; i++) consultar("06000").andExpect(status().isOk());
        consultar("06000").andExpect(status().isTooManyRequests());
        verify(postali, times(30)).consultar("06000");
    }
}
