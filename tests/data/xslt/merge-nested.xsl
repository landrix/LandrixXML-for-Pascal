<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f"
  xmlns:err="http://www.w3.org/2005/xqt-errors" exclude-result-prefixes="xs f err">
<!-- xsl:merge in an xsl:merge-action: the select of the inner
     xsl:merge-source sees the outer current merge group, the inner
     xsl:merge-action its own, and the outer one is back after it;
     xsl:for-each, xsl:for-each-group, xsl:sort and xsl:with-param in an
     xsl:merge-action see the current merge group and key; a merge key
     sees the current group of xsl:for-each-group; xsl:next-match in an
     xsl:merge-action (the current template rule stays) -->
<xsl:output omit-xml-declaration="yes" indent="yes"/>
<xsl:template name="show">
  <xsl:param name="key"/>
  <xsl:param name="group"/>
  <shown key="{$key}" group="{$group}"/>
</xsl:template>
<xsl:template match="h">
  <xsl:merge>
    <xsl:merge-source select="../e[@k = '3']"><xsl:merge-key select="@k"/></xsl:merge-source>
    <xsl:merge-action><rule><xsl:next-match/></rule></xsl:merge-action>
  </xsl:merge>
</xsl:template>
<xsl:template match="e" priority="-1"><e-rule/></xsl:template>
<xsl:template match="*" priority="-2"><any-rule name="{name()}"/></xsl:template>
<xsl:template match="/">
<out>
<xsl:merge>
  <xsl:merge-source name="a" select="1, 2, 2"><xsl:merge-key select="."/></xsl:merge-source>
  <xsl:merge-action>
    <outer k="{current-merge-key()}" n="{count(current-merge-group())}">
      <xsl:merge>
        <xsl:merge-source name="b" select="current-merge-group(), current-merge-key() + 5, 7">
          <xsl:merge-key select=". * 10"/>
        </xsl:merge-source>
        <xsl:merge-action>
          <inner k="{current-merge-key()}" n="{count(current-merge-group('b'))}"/>
        </xsl:merge-action>
      </xsl:merge>
      <xsl:for-each select="10, 20">
        <each v="{. + current-merge-key()}" n="{count(current-merge-group('a'))}">
          <xsl:for-each-group select="1, 1" group-by=".">
            <xsl:value-of select="current-merge-key(), count(current-group())"/>
          </xsl:for-each-group>
        </each>
      </xsl:for-each>
      <sorted>
        <xsl:perform-sort select="3, 1, 2">
          <xsl:sort select="(. + current-merge-key()) mod 3"/>
        </xsl:perform-sort>
      </sorted>
      <xsl:call-template name="show">
        <xsl:with-param name="key" select="current-merge-key()"/>
        <xsl:with-param name="group" select="current-merge-group()"/>
      </xsl:call-template>
    </outer>
  </xsl:merge-action>
</xsl:merge>
<xsl:for-each-group select="1, 2, 3, 5" group-by=". mod 2">
  <xsl:merge>
    <xsl:merge-source select="current-group()">
      <xsl:merge-key select=". + current-grouping-key() + count(current-group())"/>
    </xsl:merge-source>
    <xsl:merge-action>
      <grouped k="{current-merge-key()}" group="{current-group()}" merge="{current-merge-group()}"/>
    </xsl:merge-action>
  </xsl:merge>
</xsl:for-each-group>
<xsl:apply-templates select="doc('_merge-a.xml')/log/h"/>
</out>
</xsl:template>
</xsl:stylesheet>
