<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:map-entry: the key atomized (a node gives xs:untypedAtomic), the key of a map in element content. -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:map="http://www.w3.org/2005/xpath-functions/map" xmlns:xs="http://www.w3.org/2001/XMLSchema"
  exclude-result-prefixes="#all">
  <xsl:template match="/">
    <xsl:variable name="k"><k>key</k></xsl:variable>
    <xsl:variable name="m" as="map(*)">
      <xsl:map-entry key="$k/k" select="'value'"/>
    </xsl:variable>
    <out untyped="{map:keys($m) instance of xs:untypedAtomic}" value="{$m('key')}"/>
  </xsl:template>
</xsl:stylesheet>
