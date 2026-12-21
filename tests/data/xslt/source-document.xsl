<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:source-document without streaming (also streamable="yes"): the
     document of href, resolved against the static base URI, is the focus
     of the body -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:template match="/">
    <out>
      <xsl:source-document href="_data.xml">
        <a n="{count(.)}" p="{position()}" l="{last()}"><xsl:value-of select="data/@v"/></a>
      </xsl:source-document>
      <xsl:variable name="f" select="'_data'"/>
      <xsl:source-document href="{$f}.xml" streamable="yes" validation="strip">
        <xsl:copy-of select="data"/>
      </xsl:source-document>
      <xsl:source-document href="_data.xml" use-accumulators="">
        <same><xsl:value-of select=". is doc('_data.xml')"/></same>
      </xsl:source-document>
    </out>
  </xsl:template>
</xsl:stylesheet>
