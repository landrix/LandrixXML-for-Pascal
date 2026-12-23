<!-- white space text nodes under xml:space="preserve" that are removed
     all the same (XSLT 3.0 4.3): the children of xsl:mode and of other
     elements that have only certain children, and the text after
     xsl:catch and before xsl:on-completion; Saxon rejects xsl:mode with
     white space (XTSE0260) -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xml:space="preserve">
<xsl:output indent="no"/>
<xsl:mode on-no-match="shallow-skip"> </xsl:mode>
<xsl:attribute-set name="s"> <xsl:attribute name="a">1</xsl:attribute> </xsl:attribute-set>
<xsl:template name="t"> <xsl:param name="p" select="0"/><p><xsl:value-of select="$p"/></p></xsl:template>
<xsl:template match="/"><o xsl:use-attribute-sets="s"><xsl:call-template name="t"> <xsl:with-param name="p" select="1"/> </xsl:call-template><xsl:apply-templates select="doc"> </xsl:apply-templates><xsl:choose> <xsl:when test="true()">when</xsl:when> </xsl:choose><xsl:try select="1 idiv 0"><xsl:catch errors="*:X" select="1"/>
  <!-- two of them -->
  <xsl:catch select="2"/> </xsl:try><xsl:iterate select="1 to 2"> <xsl:param name="n" select="0"/> <xsl:on-completion select="$n"/><xsl:next-iteration> <xsl:with-param name="n" select="$n + ."/> </xsl:next-iteration></xsl:iterate><xsl:analyze-string select="'xay'" regex="a"> <xsl:matching-substring>[<xsl:value-of select="."/>]</xsl:matching-substring> <xsl:non-matching-substring><xsl:value-of select="."/></xsl:non-matching-substring> </xsl:analyze-string><xsl:if test="true()"> kept </xsl:if></o></xsl:template>
</xsl:stylesheet>
