<?xml version="1.0" encoding="UTF-8"?>
<!-- doc(), doc-available(), unparsed-text() and json-doc() in an initial
     match selection: relative URIs against that of the stylesheet; the
     document is the one doc() of the stylesheet gives -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:xs="http://www.w3.org/2001/XMLSchema" exclude-result-prefixes="xs">
  <xsl:template match=".">
    <item n="{position()}"><xsl:value-of select="."/></item>
  </xsl:template>
  <xsl:template match="@* | node()">
    <node n="{position()}" name="{name()}" root="{name(/*)}">
      <xsl:sequence select="deep-equal(root(.), doc('_data.xml'))"/>
    </node>
  </xsl:template>
</xsl:stylesheet>
