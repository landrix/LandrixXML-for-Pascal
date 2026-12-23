<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:err="http://www.w3.org/2005/xqt-errors" exclude-result-prefixes="err">
<!-- xsl:merge clears the current template rule (XSLT 3.0 6.8):
     xsl:next-match and xsl:apply-imports in an xsl:merge-action are
     XTDE0560, also when the context item is the node the rule matched;
     the rule is back after the xsl:merge (Saxon difference merge-rule:
     Saxon keeps the rule in xsl:merge-action; our result in
     merge-rule.ours) -->
<xsl:output omit-xml-declaration="yes" indent="yes"/>
<xsl:template match="h">
  <h>
    <xsl:merge>
      <xsl:merge-source select="../e[@k = '3']"><xsl:merge-key select="@k"/></xsl:merge-source>
      <xsl:merge-action>
        <other><xsl:try><xsl:next-match/><xsl:catch errors="*" select="local-name-from-QName($err:code)"/></xsl:try></other>
      </xsl:merge-action>
    </xsl:merge>
    <xsl:merge>
      <xsl:merge-source select="."><xsl:merge-key select="string(.)"/></xsl:merge-source>
      <xsl:merge-action>
        <same><xsl:try><xsl:next-match/><xsl:catch errors="*" select="local-name-from-QName($err:code)"/></xsl:try></same>
        <imports><xsl:try><xsl:apply-imports/><xsl:catch errors="*" select="local-name-from-QName($err:code)"/></xsl:try></imports>
      </xsl:merge-action>
    </xsl:merge>
    <after><xsl:next-match/></after>
  </h>
</xsl:template>
<xsl:template match="e" priority="-1"><e-rule/></xsl:template>
<xsl:template match="*" priority="-2"><any-rule name="{name()}"/></xsl:template>
<xsl:template match="/">
<out>
<xsl:apply-templates select="doc('_merge-a.xml')/log/h"/>
</out>
</xsl:template>
</xsl:stylesheet>
