<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:call-template in an xsl:attribute-set, an xsl:key or an
     xsl:accumulator-rule: no xsl:template is its ancestor, so the base
     set of tunnel parameters is empty (XSLT 3.0 10.1.3) and the called
     template takes its default; a tunnel parameter the call itself gives
     goes on; the template that uses the attribute set keeps its own
     (Saxon difference attribute-set-tunnel: Saxon passes the tunnel
     parameters of the template on to the attribute set and the key; our
     result in attribute-set-tunnel.ours) -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:output omit-xml-declaration="yes"/>
  <xsl:mode use-accumulators="a"/>
  <xsl:attribute-set name="s">
    <xsl:attribute name="inherited"><xsl:call-template name="value"/></xsl:attribute>
    <xsl:attribute name="given">
      <xsl:call-template name="outer">
        <xsl:with-param name="p" tunnel="yes" select="'given'"/>
      </xsl:call-template>
    </xsl:attribute>
  </xsl:attribute-set>
  <xsl:key name="k" match="/*"><xsl:call-template name="value"/></xsl:key>
  <xsl:accumulator name="a" initial-value="''">
    <xsl:accumulator-rule match="/*"><xsl:call-template name="value"/></xsl:accumulator-rule>
  </xsl:accumulator>
  <xsl:template name="outer"><xsl:call-template name="value"/></xsl:template>
  <xsl:template name="value">
    <xsl:param name="p" tunnel="yes" select="'default'"/>
    <xsl:sequence select="$p"/>
  </xsl:template>
  <xsl:template match="/">
    <xsl:call-template name="user">
      <xsl:with-param name="p" tunnel="yes" select="'tunnel'"/>
    </xsl:call-template>
  </xsl:template>
  <xsl:template name="user">
    <out key="{exists(key('k', 'default'))}" accumulator="{/*/accumulator-before('a')}">
      <set xsl:use-attribute-sets="s"><xsl:call-template name="value"/></set>
    </out>
  </xsl:template>
</xsl:stylesheet>
