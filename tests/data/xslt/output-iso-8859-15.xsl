<?xml version="1.0" encoding="UTF-8"?>
<!-- the output encoding iso-8859-15: characters it has are one byte (the euro
     sign, S with caron), others character references;
     json escapes them -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:output method="xml" encoding="iso-8859-15" indent="no" cdata-section-elements="c"/>
  <xsl:template match="/">
    <xsl:variable name="t" select="'&#xE4;&#x20AC;&#x201E;&#x160;&#x17E;&#x178;&#x152;&#xA4;&#xA0;&#x3B1;&#x1F600;'"/>
    <r t="{$t}">
      <xsl:value-of select="$t"/>
      <c><xsl:value-of select="$t"/></c>
      <xsl:comment select="'&#x20AC;&#xE4;'"/>
      <j><xsl:value-of select="serialize($t, map{'method':'json', 'encoding':'iso-8859-15'})"/></j>
      <x><xsl:value-of select="serialize($t, map{'method':'xml', 'encoding':'iso-8859-15', 'omit-xml-declaration':true()})"/></x>
    </r>
  </xsl:template>
</xsl:stylesheet>
