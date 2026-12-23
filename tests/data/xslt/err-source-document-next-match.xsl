<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- xsl:source-document clears the current template rule (XSLT 3.0 6.8):
     xsl:next-match inside is XTDE0560 -->
<xsl:template match="doc">
  <out><xsl:source-document href="_merge-a.xml"><xsl:next-match/></xsl:source-document></out>
</xsl:template>
<xsl:template match="document-node()[log]" priority="-3"><document/></xsl:template>
</xsl:stylesheet>
