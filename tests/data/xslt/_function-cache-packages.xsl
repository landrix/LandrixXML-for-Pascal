<?xml version="1.0" encoding="UTF-8"?>
<!-- the library package of case function-cache-packages -->
<xsl:package name="urn:function-cache-packages" version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:c="urn:function-cache-packages">
  <xsl:function name="c:f" cache="yes"><xsl:param name="x"/><xsl:sequence select="'library ' || $x"/></xsl:function>
  <xsl:function name="c:call" visibility="public"><xsl:param name="x"/><xsl:sequence select="c:f($x)"/></xsl:function>
  <xsl:function name="c:o" visibility="public" cache="yes">
    <xsl:param name="x"/>
    <xsl:sequence select="'original ' || $x"/>
  </xsl:function>
</xsl:package>
